import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';
import 'package:eye_lens/features/speech/logic/document_audio_player.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_cache.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_synthesizer.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

class _FakeSynthesizer implements TtsAudioSynthesizer {
  @override
  bool isSupported;
  bool shouldFail;
  int synthesizeCalls = 0;
  int cancelCalls = 0;
  int durationPerSegmentMs;

  _FakeSynthesizer({
    this.shouldFail = false,
    this.durationPerSegmentMs = 5000,
  }) : isSupported = true;

  @override
  Future<SynthesizedAudioResult?> synthesizeBatch({
    required int sessionId,
    required String outputPath,
    required List<PlannedTtsSegment> segments,
    void Function(int completed, int total)? onProgress,
  }) async {
    synthesizeCalls++;
    if (shouldFail) {
      throw const TtsSynthesisUnavailableException('simulated failure');
    }

    await File(outputPath).writeAsBytes(List<int>.filled(1024, 7));

    var cursorMs = 0;
    final outSegments = <SynthesizedSegmentTiming>[];
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      final startMs = cursorMs;
      final endMs = startMs + durationPerSegmentMs;
      outSegments.add(
        SynthesizedSegmentTiming(
          index: s.index,
          charStart: s.charStart,
          charEnd: s.charEnd,
          languageCode: s.languageCode,
          startMs: startMs,
          endMs: endMs,
          speechStartMs: startMs + 100,
          speechEndMs: endMs - 100,
        ),
      );
      cursorMs = endMs + s.pauseAfterMs;
      onProgress?.call(i + 1, segments.length);
    }

    return SynthesizedAudioResult(
      filePath: outputPath,
      totalDuration: Duration(milliseconds: cursorMs),
      sampleRate: 24000,
      segments: outSegments,
    );
  }

  @override
  Future<void> cancel({int? sessionId}) async {
    cancelCalls++;
  }

  @override
  Future<void> refreshVoices() async {}
}

class _FakeAudioAdapter implements AudioPlayerAdapter {
  final StreamController<Duration> _posCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<AudioPlayerPlaybackState> _stateCtrl =
      StreamController<AudioPlayerPlaybackState>.broadcast();

  String? loadedPath;
  Duration? loadedDuration;
  Duration currentPosition = Duration.zero;
  double currentSpeed = 1.0;
  bool isPlaying = false;
  final List<Duration> seekHistory = [];

  @override
  Stream<Duration> get positionStream => _posCtrl.stream;

  @override
  Stream<AudioPlayerPlaybackState> get playbackStateStream => _stateCtrl.stream;

  void emitPosition(Duration d) {
    currentPosition = d;
    _posCtrl.add(d);
  }

  void emitCompleted() {
    isPlaying = false;
    _stateCtrl.add(
      const AudioPlayerPlaybackState(playing: false, completed: true),
    );
  }

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
  }) async {
    loadedPath = filePath;
    currentPosition = initialPosition ?? Duration.zero;
    return loadedDuration;
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    _stateCtrl.add(
      const AudioPlayerPlaybackState(playing: true, completed: false),
    );
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _stateCtrl.add(
      const AudioPlayerPlaybackState(playing: false, completed: false),
    );
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    currentPosition = Duration.zero;
  }

  @override
  Future<void> seek(Duration position) async {
    seekHistory.add(position);
    currentPosition = position;
    _posCtrl.add(position);
  }

  @override
  Future<void> setSpeed(double speed) async {
    currentSpeed = speed;
  }

  @override
  Future<void> dispose() async {
    await _posCtrl.close();
    await _stateCtrl.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          return 1;
        });
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('eyelens_doc_player_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  DocumentAudioPlayer makePlayer({
    required _FakeSynthesizer synth,
    required _FakeAudioAdapter adapter,
  }) {
    return DocumentAudioPlayer(
      synthesizer: synth,
      audioAdapter: adapter,
      cache: TtsAudioCache(directoryProvider: () async => tempDir),
    );
  }

  group('DocumentAudioPlayer (Spotify-grade audio seek bar)', () {
    const sampleText =
        'Halo dunia, ini paragraf pertama.\n\n'
        'This is the second English paragraph.';

    test('durasi terkunci eksak dan seek bar tidak pernah mundur', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 10000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );

      // 2 segmen × 10 detik + 300ms jeda paragraf = 20.300 ms eksak
      final lockedTotal = player.totalDurationNotifier.value;
      expect(lockedTotal, const Duration(milliseconds: 20300));
      expect(player.isPlayingNotifier.value, isTrue);

      var lastProgress = 0.0;
      for (var ms = 0; ms <= 20300; ms += 500) {
        adapter.emitPosition(Duration(milliseconds: ms));
        await Future<void>.delayed(Duration.zero);

        expect(player.totalDurationNotifier.value, lockedTotal);
        expect(player.progressNotifier.value, greaterThanOrEqualTo(lastProgress));
        lastProgress = player.progressNotifier.value;
      }

      // Bahasa aktif otomatis berpindah saat melewati paragraf kedua
      adapter.emitPosition(const Duration(milliseconds: 12000));
      await Future<void>.delayed(Duration.zero);
      expect(player.activeLanguageCodeNotifier.value, 'en-US');

      await player.dispose();
    });

    test('drag slider pratinjau tanpa flicker dan hanya seek 1x saat dilepas', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 10000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );

      adapter.emitPosition(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);

      player.beginSeek();
      player.updateSeekPreview(0.5);
      // Saat drag, posisi stream lama dari ExoPlayer tidak boleh menimpa pratinjau!
      adapter.emitPosition(const Duration(seconds: 3));
      await Future<void>.delayed(Duration.zero);

      expect(player.progressNotifier.value, closeTo(0.5, 0.01));
      expect(adapter.seekHistory, isEmpty);

      await player.commitSeek(0.75);
      expect(adapter.seekHistory.length, 1);
      expect(
        adapter.seekHistory.first.inMilliseconds,
        closeTo((20300 * 0.75).round(), 5),
      );

      await player.dispose();
    });

    test('tombol +10s dan -10s melompat tepat 10 detik audio asli', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 15000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );

      adapter.emitPosition(const Duration(seconds: 4));
      await Future<void>.delayed(Duration.zero);

      await player.seekRelativeSeconds(10);
      expect(player.positionNotifier.value, const Duration(seconds: 14));

      await player.seekRelativeSeconds(-10);
      expect(player.positionNotifier.value, const Duration(seconds: 4));

      await player.dispose();
    });

    test('tap kata melompat ke detik asli kata dalam 1x seek', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 10000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );

      final secondParaOffset = sampleText.indexOf('This');
      await player.seekToCharIndex(secondParaOffset);

      expect(adapter.seekHistory.length, 1);
      expect(player.currentCharIndexNotifier.value, secondParaOffset);
      // Segmen 2 dimulai pada 10300ms + 100ms speechStartMs = 10400ms
      expect(
        player.positionNotifier.value,
        const Duration(milliseconds: 10400),
      );

      await player.dispose();
    });

    test('ganti speed berlaku real-time tanpa re-sintesis dan tanpa lompat', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 10000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );

      adapter.emitPosition(const Duration(seconds: 8));
      await Future<void>.delayed(Duration.zero);
      final beforeTotal = player.totalDurationNotifier.value;
      final beforeProgress = player.progressNotifier.value;

      await player.setSpeed(2.0);

      expect(synth.synthesizeCalls, 1);
      expect(adapter.currentSpeed, 2.0);
      expect(player.totalDurationNotifier.value, beforeTotal);
      expect(player.progressNotifier.value, beforeProgress);

      await player.dispose();
    });

    test('cache hit melewati sintesis ulang dan replay setelah selesai instan', () async {
      final synth = _FakeSynthesizer(durationPerSegmentMs: 4000);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: true,
      );
      expect(synth.synthesizeCalls, 1);

      // Selesai diputar -> posisi terkunci di ujung 100%
      adapter.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(player.isPlayingNotifier.value, isFalse);
      expect(player.progressNotifier.value, 1.0);

      // Tekan play lagi -> mulai dari 00:00 tanpa sintesis ulang
      await player.play();
      expect(player.positionNotifier.value, Duration.zero);
      expect(player.isPlayingNotifier.value, isTrue);
      expect(synth.synthesizeCalls, 1);

      // Muat ulang dokumen yang sama -> hit cache!
      await player.loadDocument(
        text: sampleText,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: false,
      );
      expect(synth.synthesizeCalls, 1);

      await player.dispose();
    });

    test('fallback aman ke streaming TTS saat synthesizer native tidak tersedia', () async {
      final synth = _FakeSynthesizer(shouldFail: true);
      final adapter = _FakeAudioAdapter();
      final player = makePlayer(synth: synth, adapter: adapter);

      await player.loadDocument(
        text: 'Halo fallback',
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
        autoPlay: false,
      );

      expect(player.isUsingFallbackStreaming, isTrue);
      expect(player.isPreparingNotifier.value, isFalse);

      await player.dispose();
    });
  });
}
