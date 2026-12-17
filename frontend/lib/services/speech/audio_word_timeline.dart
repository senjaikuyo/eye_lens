import 'dart:math';

import 'package:eye_lens/services/speech/audio_word_estimator.dart';

export 'package:eye_lens/services/speech/audio_word_estimator.dart';

/// Metadata waktu eksak satu segmen hasil sintesis WAV native.
class SynthesizedSegmentTiming {
  final int index;
  final int charStart;
  final int charEnd;
  final String languageCode;
  final int startMs;
  final int endMs;
  final int speechStartMs;
  final int speechEndMs;

  const SynthesizedSegmentTiming({
    required this.index,
    required this.charStart,
    required this.charEnd,
    required this.languageCode,
    required this.startMs,
    required this.endMs,
    required this.speechStartMs,
    required this.speechEndMs,
  });

  factory SynthesizedSegmentTiming.fromMap(Map<Object?, Object?> map) {
    final startMs = (map['startMs'] as num?)?.toInt() ?? 0;
    final endMs = (map['endMs'] as num?)?.toInt() ?? startMs;
    final rawSpeechStart = (map['speechStartMs'] as num?)?.toInt() ?? startMs;
    final rawSpeechEnd = (map['speechEndMs'] as num?)?.toInt() ?? endMs;
    final safeSpeechStart = rawSpeechStart.clamp(startMs, endMs);
    final safeSpeechEnd = rawSpeechEnd.clamp(safeSpeechStart, endMs);

    return SynthesizedSegmentTiming(
      index: (map['index'] as num?)?.toInt() ?? 0,
      charStart: (map['charStart'] as num?)?.toInt() ?? 0,
      charEnd: (map['charEnd'] as num?)?.toInt() ?? 0,
      languageCode: (map['languageCode'] as String?) ?? 'id-ID',
      startMs: startMs,
      endMs: endMs,
      speechStartMs: safeSpeechStart,
      speechEndMs: safeSpeechEnd,
    );
  }

  Map<String, Object> toJson() => {
    'index': index,
    'charStart': charStart,
    'charEnd': charEnd,
    'languageCode': languageCode,
    'startMs': startMs,
    'endMs': endMs,
    'speechStartMs': speechStartMs,
    'speechEndMs': speechEndMs,
  };
}

/// Rentang waktu satu kata di dalam timeline audio nyata.
class AudioWordTiming {
  final String word;
  final int charStart;
  final int charEnd;
  final int segmentIndex;
  final String languageCode;
  final Duration startTime;
  final Duration endTime;

  const AudioWordTiming({
    required this.word,
    required this.charStart,
    required this.charEnd,
    required this.segmentIndex,
    required this.languageCode,
    required this.startTime,
    required this.endTime,
  });
}

/// Peta sinkronisasi dua arah antara posisi audio nyata (ExoPlayer / WAV)
/// dan posisi kata pada teks dokumen.
///
/// Alur Baca Suara (TTS):
/// 1. [DocumentAudioPlayer] menerima hasil sintesis WAV dari [TtsAudioSynthesizer].
/// 2. [AudioWordTimeline] mengunci setiap batas segmen pada durasi PCM WAV asli
///    + batas energi suara (`speechStartMs..speechEndMs`).
/// 3. [AudioWordEstimator] membagi durasi internal segmen ke tiap kata agar
///    highlight tetap akurat dan error selalu reset ke 0 ms di tiap batas segmen.
class AudioWordTimeline {
  final String text;
  final Duration totalDuration;
  final List<SynthesizedSegmentTiming> segments;
  final List<AudioWordTiming> words;

  static final RegExp _wordPattern = RegExp(r'\S+');

  AudioWordTimeline._({
    required this.text,
    required this.totalDuration,
    required this.segments,
    required this.words,
  });

  factory AudioWordTimeline.fromSynthesizedSegments({
    required String text,
    required Duration totalDuration,
    required List<SynthesizedSegmentTiming> segments,
  }) {
    if (text.isEmpty || segments.isEmpty) {
      return AudioWordTimeline._(
        text: text,
        totalDuration: totalDuration,
        segments: segments,
        words: const [],
      );
    }

    final allWords = <AudioWordTiming>[];
    var monotonicCursorMs = 0;

    for (final seg in segments) {
      monotonicCursorMs = _appendSegmentWords(
        text: text,
        seg: seg,
        monotonicCursorMs: monotonicCursorMs,
        outWords: allWords,
      );
    }

    return AudioWordTimeline._(
      text: text,
      totalDuration: totalDuration,
      segments: segments,
      words: allWords,
    );
  }

  static int _appendSegmentWords({
    required String text,
    required SynthesizedSegmentTiming seg,
    required int monotonicCursorMs,
    required List<AudioWordTiming> outWords,
  }) {
    final safeStart = seg.charStart.clamp(0, text.length);
    final safeEnd = seg.charEnd.clamp(safeStart, text.length);
    if (safeEnd <= safeStart) return monotonicCursorMs;

    final matches = _wordPattern
        .allMatches(text.substring(safeStart, safeEnd))
        .toList();
    if (matches.isEmpty) return monotonicCursorMs;

    final hasSpeechBounds = seg.speechEndMs > seg.speechStartMs;
    final activeStartMs = max(
      monotonicCursorMs,
      hasSpeechBounds ? seg.speechStartMs : seg.startMs,
    );
    final activeEndMs = max(
      activeStartMs,
      hasSpeechBounds ? seg.speechEndMs : seg.endMs,
    );
    final spanMs = activeEndMs - activeStartMs;

    final weights = <double>[
      for (final m in matches)
        estimateSpokenWeight(m.group(0)!, seg.languageCode),
    ];
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

    var cursorMs = monotonicCursorMs;
    var accumulatedWeight = 0.0;
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final wordStartMs = totalWeight > 0
          ? activeStartMs + ((accumulatedWeight / totalWeight) * spanMs).round()
          : activeStartMs;
      accumulatedWeight += weights[i];
      final isLast = i == matches.length - 1;
      final rawEndMs = isLast || totalWeight <= 0
          ? activeEndMs
          : activeStartMs + ((accumulatedWeight / totalWeight) * spanMs).round();

      final clampedStartMs = max(cursorMs, wordStartMs);
      final clampedEndMs = max(clampedStartMs, rawEndMs);
      cursorMs = clampedEndMs;

      outWords.add(
        AudioWordTiming(
          word: m.group(0)!,
          charStart: safeStart + m.start,
          charEnd: safeStart + m.end,
          segmentIndex: seg.index,
          languageCode: seg.languageCode,
          startTime: Duration(milliseconds: clampedStartMs),
          endTime: Duration(milliseconds: clampedEndMs),
        ),
      );
    }
    return cursorMs;
  }

  bool get isEmpty => words.isEmpty || totalDuration <= Duration.zero;

  /// Mencari kata yang sedang berbunyi pada [position] dengan binary search O(log N).
  AudioWordTiming? wordAtPosition(Duration position) {
    if (words.isEmpty) return null;
    final posMs = position.inMilliseconds;
    if (posMs <= words.first.startTime.inMilliseconds) return words.first;
    if (posMs >= words.last.endTime.inMilliseconds) return words.last;

    var low = 0;
    var high = words.length - 1;
    var bestIdx = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final item = words[mid];
      if (posMs < item.startTime.inMilliseconds) {
        high = mid - 1;
      } else if (posMs >= item.endTime.inMilliseconds) {
        bestIdx = mid;
        low = mid + 1;
      } else {
        return item;
      }
    }
    return words[bestIdx];
  }

  /// Indeks karakter aktif yang sesuai dengan posisi audio nyata [position].
  int charIndexForPosition(Duration position) {
    if (words.isEmpty || text.isEmpty) return 0;
    if (totalDuration > Duration.zero && position >= totalDuration) {
      return text.length;
    }
    return wordAtPosition(position)?.charStart ?? 0;
  }

  /// Kode bahasa (`id-ID` / `en-US`) segmen yang aktif pada [position].
  String? languageCodeAtPosition(Duration position) {
    if (segments.isEmpty) return null;
    final posMs = position.inMilliseconds;
    if (posMs <= segments.first.startMs) return segments.first.languageCode;
    if (posMs >= segments.last.endMs) return segments.last.languageCode;

    var low = 0;
    var high = segments.length - 1;
    var best = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final seg = segments[mid];
      if (posMs < seg.startMs) {
        high = mid - 1;
      } else if (posMs >= seg.endMs) {
        best = mid;
        low = mid + 1;
      } else {
        return seg.languageCode;
      }
    }
    return segments[best].languageCode;
  }

  /// Mencari posisi waktu audio (detik asli) untuk [charIndex] saat user mengetuk kata.
  Duration positionForCharIndex(int charIndex) {
    if (words.isEmpty || text.isEmpty || charIndex < 0) return Duration.zero;
    if (charIndex >= text.length) return totalDuration;

    var low = 0;
    var high = words.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final item = words[mid];
      if (charIndex < item.charStart) {
        high = mid - 1;
      } else if (charIndex > item.charEnd) {
        low = mid + 1;
      } else {
        return item.startTime;
      }
    }
    return low >= words.length ? words.last.startTime : words[low].startTime;
  }

  double progressForPosition(Duration position) {
    final totalMs = totalDuration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    return (position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  Duration positionForProgress(double progress) {
    final totalMs = totalDuration.inMilliseconds;
    if (totalMs <= 0) return Duration.zero;
    return Duration(
      milliseconds: (progress.clamp(0.0, 1.0) * totalMs).round(),
    );
  }

  /// Estimasi bobot ucap relatif sebuah kata (didelegasikan ke [AudioWordEstimator]).
  static double estimateSpokenWeight(String rawWord, String languageCode) =>
      AudioWordEstimator.estimateSpokenWeight(rawWord, languageCode);

  static String formatDuration(Duration d) {
    final totalSeconds = max(0, d.inSeconds);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }
}
