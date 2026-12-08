import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';

/// Hasil sintesis satu dokumen ke satu berkas WAV beserta manifest segmen eksak.
class SynthesizedAudioResult {
  final String filePath;
  final Duration totalDuration;
  final int sampleRate;
  final List<SynthesizedSegmentTiming> segments;
  final Map<String, String> missingVoices;

  const SynthesizedAudioResult({
    required this.filePath,
    required this.totalDuration,
    required this.sampleRate,
    required this.segments,
    this.missingVoices = const {},
  });
}

/// Dilempar ketika synthesizer native tidak tersedia (platform non-Android,
/// test widget tanpa mock channel native, atau kegagalan mesin TTS OEM).
class TtsSynthesisUnavailableException implements Exception {
  final String message;

  const TtsSynthesisUnavailableException(this.message);

  @override
  String toString() => 'TtsSynthesisUnavailableException: $message';
}

/// Kontrak synthesizer audio TTS offline agar mudah diuji secara terisolasi.
abstract class TtsAudioSynthesizer {
  bool get isSupported;

  /// Mensintesis daftar [segments] menjadi satu berkas WAV di [outputPath].
  /// Mengembalikan `null` bila sesi dibatalkan sebelum selesai.
  Future<SynthesizedAudioResult?> synthesizeBatch({
    required int sessionId,
    required String outputPath,
    required List<PlannedTtsSegment> segments,
    void Function(int completed, int total)? onProgress,
  });

  Future<void> cancel({int? sessionId});

  Future<void> refreshVoices();
}

/// Implementasi Android native berbasis `MethodChannel` + `EventChannel`
/// yang terhubung ke `TtsAudioSynthesizer.kt` di `MainActivity`.
class MethodChannelTtsAudioSynthesizer implements TtsAudioSynthesizer {
  static const MethodChannel _methodChannel = MethodChannel(
    'com.example.eye_lens/tts_synthesizer',
  );
  static const EventChannel _progressChannel = EventChannel(
    'com.example.eye_lens/tts_synthesizer_progress',
  );

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<SynthesizedAudioResult?> synthesizeBatch({
    required int sessionId,
    required String outputPath,
    required List<PlannedTtsSegment> segments,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (!isSupported) {
      throw const TtsSynthesisUnavailableException(
        'Native TTS synthesizer hanya tersedia di Android.',
      );
    }

    StreamSubscription<dynamic>? progressSub;
    if (onProgress != null) {
      try {
        progressSub = _progressChannel.receiveBroadcastStream().listen(
          (dynamic event) {
            if (event is! Map) return;
            final eventSession = (event['sessionId'] as num?)?.toInt();
            if (eventSession != sessionId) return;
            final completed = (event['completed'] as num?)?.toInt() ?? 0;
            final total = (event['total'] as num?)?.toInt() ?? segments.length;
            onProgress(completed, total);
          },
          onError: (_) {},
        );
      } catch (_) {
        // Abaikan bila EventChannel tidak tersedia di lingkungan test.
      }
    }

    try {
      final raw = await _methodChannel.invokeMethod<dynamic>(
        'synthesizeBatch',
        <String, Object>{
          'sessionId': sessionId,
          'outputPath': outputPath,
          'segments': [for (final s in segments) s.toChannelMap()],
        },
      );

      if (raw is! Map) {
        throw const TtsSynthesisUnavailableException(
          'Respons synthesizer native tidak valid.',
        );
      }

      if (raw['cancelled'] == true) {
        return null;
      }

      final filePath = raw['filePath'] as String?;
      final totalDurationMs = (raw['totalDurationMs'] as num?)?.toInt() ?? 0;
      final sampleRate = (raw['sampleRate'] as num?)?.toInt() ?? 24000;
      final rawSegments = raw['segments'];

      if (filePath == null ||
          filePath.isEmpty ||
          totalDurationMs <= 0 ||
          rawSegments is! List ||
          rawSegments.isEmpty) {
        throw const TtsSynthesisUnavailableException(
          'Berkas audio hasil sintesis kosong.',
        );
      }

      final parsedSegments = <SynthesizedSegmentTiming>[
        for (final item in rawSegments)
          if (item is Map) SynthesizedSegmentTiming.fromMap(item),
      ];

      final missingVoices = <String, String>{};
      final rawMissing = raw['missingVoices'];
      if (rawMissing is Map) {
        for (final entry in rawMissing.entries) {
          if (entry.key is String && entry.value is String) {
            missingVoices[entry.key as String] = entry.value as String;
          }
        }
      }

      return SynthesizedAudioResult(
        filePath: filePath,
        totalDuration: Duration(milliseconds: totalDurationMs),
        sampleRate: sampleRate,
        segments: parsedSegments,
        missingVoices: missingVoices,
      );
    } on MissingPluginException catch (e) {
      throw TtsSynthesisUnavailableException(e.message ?? 'Plugin tidak tersedia');
    } on PlatformException catch (e) {
      throw TtsSynthesisUnavailableException(
        e.message ?? e.code,
      );
    } finally {
      await progressSub?.cancel();
    }
  }

  @override
  Future<void> cancel({int? sessionId}) async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<dynamic>(
        'cancel',
        <String, Object?>{'sessionId': sessionId},
      );
    } catch (_) {}
  }

  @override
  Future<void> refreshVoices() async {
    if (!isSupported) return;
    try {
      await _methodChannel.invokeMethod<dynamic>('refreshVoices');
    } catch (_) {}
  }
}
