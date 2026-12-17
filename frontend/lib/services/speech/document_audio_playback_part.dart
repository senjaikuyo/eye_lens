part of 'document_audio_player.dart';

/// Bagian kontrol pemutaran, seek presisi, kecepatan, dan sinkronisasi stream
/// untuk [DocumentAudioPlayer].
extension _DocumentAudioPlaybackPart on DocumentAudioPlayer {
  Future<void> _playImpl() async {
    if (_disposed || _text.trim().isEmpty) return;

    if (isPreparingNotifier.value) {
      _playWhenPrepared = true;
      return;
    }

    if (_usingFallbackStreaming) {
      await _startFallbackStreaming(
        startCharIndex: _hasPlayedToEnd ? 0 : currentCharIndexNotifier.value,
      );
      return;
    }

    if (_isPreparedForCurrentDoc && _timeline != null) {
      if (_hasPlayedToEnd) {
        _hasPlayedToEnd = false;
        await _seekInternal(Duration.zero);
      }
      await _audioAdapter.setSpeed(_speed);
      if (_disposed) return;
      await _audioAdapter.play();
      if (_disposed) return;
      _status = AudioPlaybackStatus.playing;
      isPlayingNotifier.value = true;
      return;
    }

    _playWhenPrepared = true;
    await _prepareAudio(
      sessionId: _sessionId,
      autoPlay: true,
      startCharIndex: _hasPlayedToEnd ? 0 : currentCharIndexNotifier.value,
    );
  }

  Future<void> _pauseImpl() async {
    if (_disposed) return;
    _playWhenPrepared = false;

    if (_usingFallbackStreaming) {
      await _fallbackTts.pause();
      if (_disposed) return;
      _status = AudioPlaybackStatus.paused;
      isPlayingNotifier.value = false;
      return;
    }

    await _audioAdapter.pause();
    if (_disposed) return;
    _status = AudioPlaybackStatus.paused;
    isPlayingNotifier.value = false;
  }

  void _updateSeekPreviewImpl(double progress) {
    final clamped = progress.clamp(0.0, 1.0);
    final tl = _timeline;
    if (tl != null && !tl.isEmpty) {
      final previewPos = tl.positionForProgress(clamped);
      progressNotifier.value = clamped;
      positionNotifier.value = previewPos;
      currentCharIndexNotifier.value = tl.charIndexForPosition(previewPos);
      final lang = tl.languageCodeAtPosition(previewPos);
      if (lang != null && activeLanguageCodeNotifier.value != lang) {
        activeLanguageCodeNotifier.value = lang;
      }
      return;
    }

    progressNotifier.value = clamped;
    if (_text.isNotEmpty) {
      currentCharIndexNotifier.value = (clamped * _text.length)
          .round()
          .clamp(0, _text.length);
    }
  }

  Future<void> _commitSeekImpl(double progress) async {
    if (_disposed) return;
    final clamped = progress.clamp(0.0, 1.0);
    final tl = _timeline;

    if (tl != null && !tl.isEmpty && _isPreparedForCurrentDoc) {
      await seekToPosition(tl.positionForProgress(clamped));
      return;
    }

    _isDragging = false;
    if (!_usingFallbackStreaming || _text.isEmpty) return;

    final targetChar = (clamped * _text.length).round().clamp(
      0,
      _text.length - 1,
    );
    _hasPlayedToEnd = false;
    progressNotifier.value = clamped;
    currentCharIndexNotifier.value = targetChar;
    if (isPlayingNotifier.value) {
      await _startFallbackStreaming(startCharIndex: targetChar);
    } else {
      await _fallbackTts.seekToCharIndex(targetChar);
    }
  }

  Future<void> _seekToPositionImpl(Duration target) async {
    if (_disposed) return;
    final tl = _timeline;
    if (tl == null || tl.isEmpty || !_isPreparedForCurrentDoc) {
      _pendingStartPosition = target;
      _isDragging = false;
      return;
    }

    final clampedMs = target.inMilliseconds.clamp(
      0,
      totalDurationNotifier.value.inMilliseconds,
    );
    await _seekInternal(Duration(milliseconds: clampedMs));
  }

  Future<void> _seekRelativeSecondsImpl(int deltaSeconds) async {
    if (_disposed || _text.trim().isEmpty) return;

    if (_isPreparedForCurrentDoc && totalDurationNotifier.value > Duration.zero) {
      final totalMs = totalDurationNotifier.value.inMilliseconds;
      final currentMs = positionNotifier.value.inMilliseconds;
      final targetMs = (currentMs + deltaSeconds * 1000).clamp(0, totalMs);
      await seekToPosition(Duration(milliseconds: targetMs));
      return;
    }

    if (!_usingFallbackStreaming || _text.isEmpty) return;
    // Fallback kasar berdasarkan ~12 karakter/detik saat tanpa WAV.
    final deltaChars = (deltaSeconds * 12 * _speed).round();
    final targetChar = (currentCharIndexNotifier.value + deltaChars).clamp(
      0,
      _text.length - 1,
    );
    await seekToCharIndex(targetChar);
  }

  Future<void> _seekToCharIndexImpl(int charIndex) async {
    if (_disposed || _text.trim().isEmpty) return;
    final safeChar = charIndex.clamp(0, _text.length);

    final tl = _timeline;
    if (tl != null && !tl.isEmpty && _isPreparedForCurrentDoc) {
      final targetPos = tl.positionForCharIndex(safeChar);
      await _seekInternal(targetPos, explicitCharIndex: safeChar);
      return;
    }

    _pendingStartCharIndex = safeChar;
    currentCharIndexNotifier.value = safeChar;
    if (_text.isNotEmpty) {
      progressNotifier.value = (safeChar / _text.length).clamp(0.0, 1.0);
    }

    if (!_usingFallbackStreaming) return;
    _hasPlayedToEnd = false;
    if (isPlayingNotifier.value) {
      await _startFallbackStreaming(startCharIndex: safeChar);
    } else {
      await _fallbackTts.seekToCharIndex(safeChar);
    }
  }

  Future<void> _seekInternal(
    Duration target, {
    int? explicitCharIndex,
  }) async {
    final tl = _timeline;
    if (tl == null) return;

    _isCommittingSeek = true;
    _hasPlayedToEnd =
        totalDurationNotifier.value > Duration.zero &&
        target >= totalDurationNotifier.value;

    // Update UI segera agar responsif dan tidak melompat balik saat await seek().
    positionNotifier.value = target;
    progressNotifier.value = tl.progressForPosition(target);
    currentCharIndexNotifier.value =
        explicitCharIndex ?? tl.charIndexForPosition(target);
    final lang = tl.languageCodeAtPosition(target);
    if (lang != null && activeLanguageCodeNotifier.value != lang) {
      activeLanguageCodeNotifier.value = lang;
    }

    try {
      await _audioAdapter.seek(target);
    } finally {
      _isDragging = false;
      _isCommittingSeek = false;
    }
  }

  void _onAudioPosition(Duration pos) {
    if (_disposed ||
        _usingFallbackStreaming ||
        !_isPreparedForCurrentDoc ||
        _isDragging ||
        _isCommittingSeek) {
      return;
    }

    final tl = _timeline;
    if (tl == null || tl.isEmpty) return;

    final total = totalDurationNotifier.value;
    final clampedPos =
        pos > total ? total : (pos < Duration.zero ? Duration.zero : pos);

    positionNotifier.value = clampedPos;
    progressNotifier.value = tl.progressForPosition(clampedPos);

    // Kompensasi latensi polling + render UI agar sorotan kata tidak tertinggal.
    final leadMs = isPlayingNotifier.value ? (110 * _speed).round() : 0;
    final rawHighlightPos = clampedPos + Duration(milliseconds: leadMs);
    final highlightPos = rawHighlightPos > total ? total : rawHighlightPos;
    currentCharIndexNotifier.value = tl.charIndexForPosition(highlightPos);

    final lang = tl.languageCodeAtPosition(highlightPos);
    if (lang != null && activeLanguageCodeNotifier.value != lang) {
      activeLanguageCodeNotifier.value = lang;
    }
  }

  void _onAudioState(AudioPlayerPlaybackState state) {
    if (_disposed || _usingFallbackStreaming || !_isPreparedForCurrentDoc) {
      return;
    }

    if (state.completed) {
      _hasPlayedToEnd = true;
      _status = AudioPlaybackStatus.completed;
      isPlayingNotifier.value = false;
      final end = totalDurationNotifier.value;
      positionNotifier.value = end;
      progressNotifier.value = end > Duration.zero ? 1.0 : 0.0;
      currentCharIndexNotifier.value = _text.length;
      unawaited(_audioAdapter.pause());
      return;
    }

    _status = state.playing
        ? AudioPlaybackStatus.playing
        : AudioPlaybackStatus.paused;
    isPlayingNotifier.value = state.playing;
  }
}
