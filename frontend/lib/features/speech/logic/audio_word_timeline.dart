import 'dart:math';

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

/// Peta sinkronisasi dua arah antara posisi audio nyata (dari ExoPlayer / WAV)
/// dan posisi kata pada teks dokumen.
///
/// Berbeda dengan `TtsTimelineMapper` lama yang menebak durasi satu dokumen penuh,
/// `AudioWordTimeline` mengunci setiap batas segmen (kalimat/klausa ~1.5–4.5 dtk)
/// pada durasi PCM WAV asli + batas energi suara (`speechStartMs..speechEndMs`),
/// lalu membagi durasi internal segmen berdasarkan bobot ucap (suku kata, angka,
/// satuan, singkatan) agar highlight tetap akurat dan error selalu reset ke 0 ms
/// di setiap batas segmen.
class AudioWordTimeline {
  final String text;
  final Duration totalDuration;
  final List<SynthesizedSegmentTiming> segments;
  final List<AudioWordTiming> words;

  static final RegExp _wordPattern = RegExp(r'\S+');
  static final RegExp _vowelClusterPattern = RegExp(r'[aiueoyAIUEOY]+');
  static final RegExp _digitPattern = RegExp(r'\d');
  static final RegExp _allCapsAcronym = RegExp(r'^[A-Z]{2,5}$');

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
      final safeStart = seg.charStart.clamp(0, text.length);
      final safeEnd = seg.charEnd.clamp(safeStart, text.length);
      if (safeEnd <= safeStart) continue;

      final slice = text.substring(safeStart, safeEnd);
      final matches = _wordPattern.allMatches(slice).toList();
      if (matches.isEmpty) continue;

      // Gunakan batas suara nyata dari deteksi RMS bila tersedia, fallback ke batas segmen.
      final activeStartMs = max(
        monotonicCursorMs,
        seg.speechEndMs > seg.speechStartMs ? seg.speechStartMs : seg.startMs,
      );
      final activeEndMs = max(
        activeStartMs,
        seg.speechEndMs > seg.speechStartMs ? seg.speechEndMs : seg.endMs,
      );
      final spanMs = activeEndMs - activeStartMs;

      final weights = <double>[
        for (final m in matches)
          estimateSpokenWeight(m.group(0)!, seg.languageCode),
      ];
      final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

      var accumulatedWeight = 0.0;
      for (var i = 0; i < matches.length; i++) {
        final m = matches[i];
        final wordStartMs = totalWeight > 0
            ? activeStartMs + ((accumulatedWeight / totalWeight) * spanMs).round()
            : activeStartMs;
        accumulatedWeight += weights[i];
        final rawEndMs = (i == matches.length - 1)
            ? activeEndMs
            : (totalWeight > 0
                  ? activeStartMs +
                        ((accumulatedWeight / totalWeight) * spanMs).round()
                  : activeEndMs);
        final clampedStartMs = max(monotonicCursorMs, wordStartMs);
        final clampedEndMs = max(clampedStartMs, rawEndMs);
        monotonicCursorMs = clampedEndMs;

        allWords.add(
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
    }

    return AudioWordTimeline._(
      text: text,
      totalDuration: totalDuration,
      segments: segments,
      words: allWords,
    );
  }

  bool get isEmpty => words.isEmpty || totalDuration <= Duration.zero;

  /// Mencari kata yang sedang berbunyi pada [position] dengan binary search O(log N).
  AudioWordTiming? wordAtPosition(Duration position) {
    if (words.isEmpty) return null;
    final posMs = position.inMilliseconds;
    if (posMs <= words.first.startTime.inMilliseconds) {
      return words.first;
    }
    if (posMs >= words.last.endTime.inMilliseconds) {
      return words.last;
    }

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
    final word = wordAtPosition(position);
    return word?.charStart ?? 0;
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
    if (words.isEmpty || text.isEmpty) return Duration.zero;
    if (charIndex < 0) return Duration.zero;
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

    if (low >= words.length) return words.last.startTime;
    return words[low].startTime;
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

  /// Estimasi bobot ucap relatif sebuah kata di dalam segmen pendek.
  ///
  /// Tidak dipakai menebak durasi dokumen — hanya untuk membagi durasi WAV asli
  /// dari 1 kalimat (~2–4 detik) ke tiap kata secara proporsional, termasuk
  /// ekspansi virtual untuk angka ("150.000", "2026"), satuan, dan singkatan.
  static double estimateSpokenWeight(String rawWord, String languageCode) {
    final trimmed = rawWord.trim();
    if (trimmed.isEmpty) return 0.5;

    final trailingPause = _trailingPunctuationWeight(trimmed);
    final core = trimmed.replaceAll(RegExp(r'^[^\w\d%]+|[^\w\d%]+$'), '');
    if (core.isEmpty) {
      return 0.6 + trailingPause;
    }

    final lower = core.toLowerCase();
    final isIndonesian = !languageCode.toLowerCase().startsWith('en');

    // Satuan & singkatan umum pada struk/label obat/dokumen
    final expansionWeight = _knownAbbreviationWeight(lower, isIndonesian);
    if (expansionWeight != null) {
      return expansionWeight + trailingPause;
    }

    // Token mengandung angka (mis. "Rp150.000", "12-08-2026", "500mg", "2026", "50%")
    if (_digitPattern.hasMatch(core)) {
      return _estimateNumericTokenWeight(core, isIndonesian) + trailingPause;
    }

    // Akronim huruf kapital (mis. "BPOM", "KTP", "OCR") biasanya dieja per huruf
    if (_allCapsAcronym.hasMatch(core) && !_vowelClusterPattern.hasMatch(core)) {
      return (core.length * 1.45) + trailingPause;
    }

    // Kata biasa: hitung suku kata dari klaster vokal + sedikit bobot panjang konsonan
    final vowelClusters = _vowelClusterPattern.allMatches(core).length;
    final syllables = max(1, vowelClusters);
    final lengthAdjustment = core.length * 0.14;
    return (syllables * 1.05) + lengthAdjustment + trailingPause;
  }

  static double _trailingPunctuationWeight(String word) {
    if (word.endsWith('.') || word.endsWith('!') || word.endsWith('?')) {
      return 1.2;
    }
    if (word.endsWith(',') || word.endsWith(';') || word.endsWith(':')) {
      return 0.85;
    }
    return 0.0;
  }

  static double? _knownAbbreviationWeight(String lower, bool isIndonesian) {
    if (isIndonesian) {
      const idWeights = <String, double>{
        'rp': 3.2, // "rupiah"
        'idr': 3.2,
        'mg': 3.8, // "miligram"
        'ml': 4.0, // "mililiter"
        'kg': 3.6, // "kilogram"
        'gr': 1.5, // "gram"
        'cm': 4.2, // "sentimeter"
        'mm': 4.2, // "milimeter"
        'km': 4.2, // "kilometer"
        'jl': 2.2, // "jalan"
        'no': 2.2, // "nomor"
        'dr': 2.2, // "dokter"
        'prof': 3.2, // "profesor"
        'hlm': 3.0, // "halaman"
        'hal': 3.0,
        'dll': 5.5, // "dan lain-lain"
        'dsb': 5.5, // "dan sebagainya"
        'dkk': 5.0, // "dan kawan-kawan"
        'yth': 4.0, // "yang terhormat"
        'wib': 4.2,
        'wita': 3.2,
        'wit': 3.8,
        '%': 2.2, // "persen"
      };
      return idWeights[lower];
    }

    const enWeights = <String, double>{
      'mg': 3.6,
      'ml': 3.8,
      'kg': 3.4,
      'cm': 3.8,
      'km': 3.8,
      'dr': 2.2,
      'mr': 2.2,
      'mrs': 2.4,
      'prof': 3.0,
      'etc': 4.0,
      'usd': 4.0,
      '%': 2.2,
    };
    return enWeights[lower];
  }

  static double _estimateNumericTokenWeight(String token, bool isIndonesian) {
    // Pecah campuran huruf+angka/simbol, mis. "Rp150.000", "500mg", "12-08-2026"
    var weight = 0.0;
    final parts = RegExp(r'\d+(?:[.,]\d+)*|[a-zA-Z]+|%').allMatches(token);
    for (final match in parts) {
      final p = match.group(0)!;
      if (_digitPattern.hasMatch(p)) {
        final digitsOnly = p.replaceAll(RegExp(r'[^\d]'), '');
        final digitCount = digitsOnly.length;
        // Tahun 4 digit / ribuan (mis. 2026, 150.000) punya suku kata jauh lebih
        // banyak daripada jumlah digitnya.
        if (digitCount <= 1) {
          weight += 2.0;
        } else if (digitCount == 2) {
          weight += 3.5;
        } else if (digitCount == 3) {
          weight += 5.2;
        } else if (digitCount == 4) {
          weight += isIndonesian ? 7.5 : 5.5;
        } else {
          weight += digitCount * (isIndonesian ? 1.85 : 1.5);
        }
      } else {
        final abbrev = _knownAbbreviationWeight(p.toLowerCase(), isIndonesian);
        weight += abbrev ?? max(1.5, p.length * 0.7);
      }
    }
    return max(2.0, weight);
  }

  static String formatDuration(Duration d) {
    final totalSeconds = max(0, d.inSeconds);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }
}
