part of 'tts_service.dart';

/// Pengendali callback engine, pemutaran per paragraf/chunk, retry offline,
/// dan operasi seek/resume untuk [TtsService].
extension _TtsPlaybackController on TtsService {
  Future<void> _initTts() async {
    await _flutterTts.setSpeechRate(0.5);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);

    _flutterTts.setStartHandler(() {
      if (_mode == TtsMode.alert || _activeUtteranceSessionId != _playbackSessionId) return;
      _state = TtsState.playing;
      onStart?.call();
    });
    _flutterTts.setCompletionHandler(_handleCompletion);
    _flutterTts.setPauseHandler(() {
      if (_mode == TtsMode.alert) return;
      _state = TtsState.paused;
      onPause?.call();
    });
    _flutterTts.setContinueHandler(() {
      if (_mode == TtsMode.alert) return;
      _state = TtsState.playing;
      onStart?.call();
    });
    _flutterTts.setProgressHandler(_handleProgress);
    _flutterTts.setErrorHandler(_handleError);
  }

  Future<void> _handleCompletion() async {
    if (_mode == TtsMode.alert) {
      _state = TtsState.stopped;
      return;
    }
    if (_state != TtsState.playing) return;
    if (_activeUtteranceSessionId != _playbackSessionId) return;

    _chunkRunner.hasFallbackRetriedCurrentChunk = false;

    if (_formattedResult != null) {
      if (_chunkRunner.paragraphChunkIndex + 1 < _chunkRunner.paragraphChunks.length) {
        await _speakNextParagraphChunk();
      } else {
        await _handleParagraphCompletion();
      }
      return;
    }

    if (_chunkRunner.rawChunkIndex + 1 < _chunkRunner.rawChunks.length) {
      await _speakNextRawChunk();
      return;
    }

    _state = TtsState.stopped;
    _chunkRunner.clearRawChunks();
    _charOffset = 0;
    _currentCharIndex = 0;
    onProgress?.call(1.0, '', _fullText.length);
    onCompletion?.call();
  }

  void _handleProgress(String text, int start, int end, String word) {
    if (_mode == TtsMode.alert || _state != TtsState.playing) return;
    if (_activeUtteranceSessionId != _playbackSessionId || _fullText.isEmpty) return;
    if (_chunkRunner.lastAttemptedChunkText != null &&
        text.isNotEmpty &&
        text != _chunkRunner.lastAttemptedChunkText) {
      return;
    }

    final int absoluteIndex;
    if (_formattedResult != null &&
        _currentParagraphIndex < _formattedResult!.paragraphs.length) {
      final currentPara = _formattedResult!.paragraphs[_currentParagraphIndex];
      final chunkOffset = _chunkRunner.currentParagraphChunkOffset(_charOffsetInParagraph);
      absoluteIndex = (currentPara.startIndex + chunkOffset + start).clamp(0, _fullText.length);
    } else {
      final chunkOffset = _chunkRunner.currentRawChunkOffset(_charOffset);
      absoluteIndex = (chunkOffset + start).clamp(0, _fullText.length);
    }

    _currentCharIndex = absoluteIndex;
    final progress = (absoluteIndex / _fullText.length).clamp(0.0, 1.0);
    onProgress?.call(progress, word, absoluteIndex);
  }

  void _handleError(dynamic msg) {
    if (_mode == TtsMode.alert) {
      _state = TtsState.stopped;
      return;
    }
    if (_activeUtteranceSessionId != _playbackSessionId) return;

    // Jaring pengaman offline: coba fallback 1x ke bahasa alternatif.
    if (_state == TtsState.playing &&
        !_chunkRunner.hasFallbackRetriedCurrentChunk &&
        _chunkRunner.lastAttemptedChunkText != null &&
        _chunkRunner.lastAttemptedChunkLanguage != null) {
      final failedLang = _chunkRunner.lastAttemptedChunkLanguage!;
      final fallbackLang = TtsVoiceManager.alternateLanguage(failedLang);
      final chunkText = _chunkRunner.lastAttemptedChunkText!;
      final sessionId = _playbackSessionId;

      _chunkRunner.hasFallbackRetriedCurrentChunk = true;
      _voiceManager.markLanguageUnavailable(failedLang);
      _voiceManager.notifyMissingVoiceOnce(failedLang, fallbackLang, onMissingVoicePack);
      unawaited(_retryChunkWithFallback(
        text: chunkText,
        fallbackLanguage: fallbackLang,
        sessionId: sessionId,
      ));
      return;
    }

    _state = TtsState.stopped;
    _paragraphPauseTimer?.cancel();
    _chunkRunner.clearRawChunks();
    _chunkRunner.clearParagraphChunks();
    onError?.call(msg.toString());
  }

  Future<void> _retryChunkWithFallback({
    required String text,
    required String fallbackLanguage,
    required int sessionId,
  }) async {
    try {
      final ok = await _applyLanguageToEngine(
        fallbackLanguage,
        sessionId: sessionId,
        allowFallback: false,
      );
      if (!ok) return;
      _chunkRunner.lastAttemptedChunkLanguage =
          _voiceManager.activeEngineLanguage;
      _activeUtteranceSessionId = sessionId;
      await _flutterTts.speak(text);
    } catch (e) {
      if (sessionId != _playbackSessionId) return;
      _state = TtsState.stopped;
      onError?.call(e.toString());
    }
  }

  Future<bool> _applyLanguageToEngine(
    String desiredLanguageCode, {
    required int sessionId,
    bool allowFallback = true,
  }) async {
    await _initFuture;
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return false;

    await _voiceManager.ensureVoicesLoaded();
    if (sessionId != _playbackSessionId || _state != TtsState.playing) return false;

    var resolved = TtsVoiceManager.normalizeSupportedCode(desiredLanguageCode);
    if (allowFallback && !_voiceManager.isLanguageVoiceAvailable(resolved)) {
      final fallback = TtsVoiceManager.alternateLanguage(resolved);
      _voiceManager.notifyMissingVoiceOnce(resolved, fallback, onMissingVoicePack);
      if (_voiceManager.isLanguageVoiceAvailable(fallback)) {
        resolved = fallback;
      }
    }

    if (resolved != _voiceManager.activeEngineLanguage) {
      await _voiceManager.applyNativeLanguageAndRate(
        resolved,
        speedMultiplier: _speedMultiplier,
      );
      if (sessionId != _playbackSessionId || _state != TtsState.playing) return false;
      _voiceManager.activeEngineLanguage = resolved;
    }

    onActiveLanguageChanged?.call(_voiceManager.activeEngineLanguage!);
    return true;
  }

  Future<void> _speakChunk(TtsSpeechChunk chunk, {required int sessionId}) async {
    _chunkRunner.hasFallbackRetriedCurrentChunk = false;
    final ok = await _applyLanguageToEngine(chunk.languageCode, sessionId: sessionId);
    if (!ok) return;

    _chunkRunner.lastAttemptedChunkText = chunk.text;
    _chunkRunner.lastAttemptedChunkLanguage = _voiceManager.activeEngineLanguage;
    _activeUtteranceSessionId = sessionId;
    await _flutterTts.speak(chunk.text);
  }

  Future<void> _handleParagraphCompletion() async {
    final result = _formattedResult;
    if (result == null) return;

    final nextIndex = _currentParagraphIndex + 1;
    if (nextIndex < result.paragraphs.length) {
      _currentParagraphIndex = nextIndex;
      _charOffsetInParagraph = 0;
      _chunkRunner.clearParagraphChunks();
      final sessionId = ++_playbackSessionId;

      _paragraphPauseTimer?.cancel();
      _paragraphPauseTimer = Timer(
        const Duration(milliseconds: TextFormatterConfig.paragraphPauseMs),
        () async {
          if (sessionId != _playbackSessionId || _state != TtsState.playing) return;
          await _speakCurrentParagraph();
        },
      );
      return;
    }

    _state = TtsState.stopped;
    _charOffset = 0;
    _currentCharIndex = 0;
    _currentParagraphIndex = 0;
    _charOffsetInParagraph = 0;
    onProgress?.call(1.0, '', _fullText.length);
    onCompletion?.call();
  }

  Future<void> _speakCurrentParagraph() async {
    final result = _formattedResult;
    if (result == null || _currentParagraphIndex >= result.paragraphs.length) {
      return;
    }

    final sessionId = _playbackSessionId;
    final para = result.paragraphs[_currentParagraphIndex];
    var textToSpeak = para.text;
    if (_charOffsetInParagraph > 0 &&
        _charOffsetInParagraph < textToSpeak.length) {
      textToSpeak = textToSpeak.substring(_charOffsetInParagraph);
    }

    if (textToSpeak.trim().isEmpty) {
      await _handleParagraphCompletion();
      return;
    }

    _chunkRunner.paragraphChunks = _chunkRunner.buildChunksForText(
      textToSpeak,
      baseOffset: _charOffsetInParagraph,
      fallbackLanguage: _voiceManager.lastDetectedLanguage,
      voiceManager: _voiceManager,
    );
    if (_chunkRunner.paragraphChunks.isEmpty) {
      await _handleParagraphCompletion();
      return;
    }
    _chunkRunner.paragraphChunkIndex = 0;
    await _speakChunk(_chunkRunner.paragraphChunks.first, sessionId: sessionId);
  }

  Future<void> _speakNextParagraphChunk() async {
    final sessionId = _playbackSessionId;
    _chunkRunner.paragraphChunkIndex++;
    if (_chunkRunner.paragraphChunkIndex >= _chunkRunner.paragraphChunks.length) return;
    await _speakChunk(_chunkRunner.paragraphChunks[_chunkRunner.paragraphChunkIndex], sessionId: sessionId);
  }

  Future<void> _speakNextRawChunk() async {
    final sessionId = _playbackSessionId;
    _chunkRunner.rawChunkIndex++;
    if (_chunkRunner.rawChunkIndex >= _chunkRunner.rawChunks.length) return;
    await _speakChunk(_chunkRunner.rawChunks[_chunkRunner.rawChunkIndex], sessionId: sessionId);
  }

  Future<void> _seekToCharIndexImpl(int targetCharIndex) async {
    if (_fullText.isEmpty) return;

    final maxLen = max(0, _fullText.length - 1);
    final targetChar = targetCharIndex.clamp(0, maxLen).toInt();
    _currentCharIndex = targetChar;
    final progress = targetChar / _fullText.length;

    if (_formattedResult != null) {
      await _seekFormattedParagraph(targetChar, progress);
      return;
    }
    await _seekRawText(targetChar, progress);
  }

  Future<void> _seekFormattedParagraph(int targetChar, double progress) async {
    final result = _formattedResult!;
    final position = _chunkRunner.findParagraphAt(targetChar, result);
    _currentParagraphIndex = position.index;
    _charOffsetInParagraph = position.offset;
    _voiceManager.lastDetectedLanguage = _voiceManager
        .resolveContextLanguageBeforeParagraph(result, _currentParagraphIndex);

    onProgress?.call(progress, '', targetChar);
    if (_state != TtsState.playing) return;

    _paragraphPauseTimer?.cancel();
    final sessionId = ++_playbackSessionId;
    await _flutterTts.stop();
    if (sessionId != _playbackSessionId) return;
    _state = TtsState.playing;
    await _speakCurrentParagraph();
  }

  Future<void> _seekRawText(int targetChar, double progress) async {
    _charOffset = targetChar;
    if (_charOffset > 0 && _charOffset < _fullText.length) {
      final spaceIndex = _fullText.indexOf(' ', _charOffset);
      if (spaceIndex != -1 && spaceIndex - _charOffset < 15) {
        _charOffset = spaceIndex + 1;
      }
    }

    final remainingText = _fullText.substring(_charOffset);
    onProgress?.call(progress, '', _charOffset);
    if (_state != TtsState.playing) return;

    final sessionId = ++_playbackSessionId;
    await _flutterTts.stop();
    if (sessionId != _playbackSessionId) return;
    _state = TtsState.playing;
    _voiceManager.lastDetectedLanguage = _voiceManager
        .resolveContextLanguageForRawPrefix(_fullText, _charOffset);
    _chunkRunner.rawChunks = _chunkRunner.buildChunksForRawText(
      remainingText,
      baseOffset: _charOffset,
      voiceManager: _voiceManager,
    );
    _chunkRunner.rawChunkIndex = 0;
    if (_chunkRunner.rawChunks.isNotEmpty) {
      await _speakChunk(_chunkRunner.rawChunks.first, sessionId: sessionId);
    }
  }
}
