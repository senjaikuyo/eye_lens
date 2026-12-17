import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Status pemutaran ringkas dari mesin audio.
class AudioPlayerPlaybackState {
  final bool playing;
  final bool completed;

  const AudioPlayerPlaybackState({
    required this.playing,
    required this.completed,
  });
}

/// Adaptor pemutar audio agar [DocumentAudioPlayer] dapat diuji penuh secara
/// unit-test tanpa bergantung pada ExoPlayer native.
///
/// Alur Baca Suara (TTS):
/// 1. [SpeechScreen] / [SpeechController] memanggil [DocumentAudioPlayer].
/// 2. [DocumentAudioPlayer] mensintesis WAV via [TtsAudioSynthesizer].
/// 3. [AudioPlayerAdapter] ([JustAudioPlayerAdapter]) memutar berkas WAV dan
///    mengirim stream posisi nyata ke [DocumentAudioPlayer].
abstract class AudioPlayerAdapter {
  Stream<Duration> get positionStream;
  Stream<AudioPlayerPlaybackState> get playbackStateStream;

  Future<Duration?> setFilePath(String filePath, {Duration? initialPosition});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> dispose();
}

/// Implementasi [AudioPlayerAdapter] berbasis `just_audio` (ExoPlayer/Media3)
/// dengan inisialisasi malas (lazy) agar aman di lingkungan test non-Android.
class JustAudioPlayerAdapter implements AudioPlayerAdapter {
  AudioPlayer? _player;
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<AudioPlayerPlaybackState> _stateController =
      StreamController<AudioPlayerPlaybackState>.broadcast();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _stateSub;
  bool _disposed = false;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;

    final created = AudioPlayer();
    _player = created;

    _positionSub = created
        .createPositionStream(
          steps: 1000,
          minPeriod: const Duration(milliseconds: 30),
          maxPeriod: const Duration(milliseconds: 50),
        )
        .listen((pos) {
          if (!_disposed) _positionController.add(pos);
        });

    _stateSub = created.playerStateStream.listen((state) {
      if (_disposed) return;
      final completed = state.processingState == ProcessingState.completed;
      _stateController.add(
        AudioPlayerPlaybackState(
          playing: state.playing && !completed,
          completed: completed,
        ),
      );
    });

    return created;
  }

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<AudioPlayerPlaybackState> get playbackStateStream =>
      _stateController.stream;

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
  }) async {
    if (_disposed) return null;
    final player = _ensurePlayer();
    return player.setFilePath(filePath, initialPosition: initialPosition);
  }

  @override
  Future<void> play() async {
    if (_disposed || _player == null) return;
    await _player!.play();
  }

  @override
  Future<void> pause() async {
    if (_disposed || _player == null) return;
    await _player!.pause();
  }

  @override
  Future<void> stop() async {
    if (_disposed || _player == null) return;
    await _player!.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    if (_disposed || _player == null) return;
    await _player!.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (_disposed || _player == null) return;
    await _player!.setSpeed(speed);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _positionSub?.cancel();
    await _stateSub?.cancel();
    await _player?.dispose();
    _player = null;
    await _positionController.close();
    await _stateController.close();
  }
}
