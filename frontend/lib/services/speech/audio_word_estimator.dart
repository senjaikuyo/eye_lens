import 'dart:math';

/// Estimator bobot ucap relatif per kata untuk sinkronisasi highlight audio.
///
/// Alur Baca Suara (TTS):
/// 1. [DocumentAudioPlayer] memuat audio WAV dan timeline kata.
/// 2. [TtsSegmentPlanner] memecah teks menjadi segmen kalimat/klausa pendek.
/// 3. [AudioWordTimeline] mengunci batas waktu segmen dari durasi WAV asli.
/// 4. [AudioWordEstimator] membagi durasi internal segmen ke tiap kata secara
///    proporsional berdasarkan suku kata, angka, satuan, dan singkatan.
class AudioWordEstimator {
  static final RegExp _vowelClusterPattern = RegExp(r'[aiueoyAIUEOY]+');
  static final RegExp _digitPattern = RegExp(r'\d');
  static final RegExp _allCapsAcronym = RegExp(r'^[A-Z]{2,5}$');
  static final RegExp _edgePunctPattern = RegExp(r'^[^\w\d%]+|[^\w\d%]+$');
  static final RegExp _numericTokenPartPattern = RegExp(
    r'\d+(?:[.,]\d+)*|[a-zA-Z]+|%',
  );
  static final RegExp _nonDigitPattern = RegExp(r'[^\d]');

  static const Map<String, double> _indonesianAbbrevWeights = {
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

  static const Map<String, double> _englishAbbrevWeights = {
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

  /// Estimasi bobot ucap relatif sebuah kata di dalam segmen pendek.
  ///
  /// Tidak dipakai menebak durasi dokumen — hanya untuk membagi durasi WAV asli
  /// dari 1 kalimat (~2–4 detik) ke tiap kata secara proporsional, termasuk
  /// ekspansi virtual untuk angka ("150.000", "2026"), satuan, dan singkatan.
  static double estimateSpokenWeight(String rawWord, String languageCode) {
    final trimmed = rawWord.trim();
    if (trimmed.isEmpty) return 0.5;

    final trailingPause = _trailingPunctuationWeight(trimmed);
    final core = trimmed.replaceAll(_edgePunctPattern, '');
    if (core.isEmpty) return 0.6 + trailingPause;

    final lower = core.toLowerCase();
    final isIndonesian = !languageCode.toLowerCase().startsWith('en');

    // Satuan & singkatan umum pada struk/label obat/dokumen.
    final expansionWeight = _knownAbbreviationWeight(lower, isIndonesian);
    if (expansionWeight != null) return expansionWeight + trailingPause;

    // Token mengandung angka (mis. "Rp150.000", "12-08-2026", "500mg", "2026").
    if (_digitPattern.hasMatch(core)) {
      return _estimateNumericTokenWeight(core, isIndonesian) + trailingPause;
    }

    // Akronim huruf kapital (mis. "BPOM", "KTP", "OCR") biasanya dieja per huruf.
    if (_allCapsAcronym.hasMatch(core) && !_vowelClusterPattern.hasMatch(core)) {
      return (core.length * 1.45) + trailingPause;
    }

    // Kata biasa: hitung suku kata dari klaster vokal + sedikit bobot konsonan.
    final vowelClusters = _vowelClusterPattern.allMatches(core).length;
    final syllables = max(1, vowelClusters);
    return (syllables * 1.05) + (core.length * 0.14) + trailingPause;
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
    final table = isIndonesian ? _indonesianAbbrevWeights : _englishAbbrevWeights;
    return table[lower];
  }

  static double _estimateNumericTokenWeight(String token, bool isIndonesian) {
    var weight = 0.0;
    for (final match in _numericTokenPartPattern.allMatches(token)) {
      final part = match.group(0)!;
      if (_digitPattern.hasMatch(part)) {
        weight += _digitGroupWeight(part, isIndonesian);
        continue;
      }
      final abbrev = _knownAbbreviationWeight(part.toLowerCase(), isIndonesian);
      weight += abbrev ?? max(1.5, part.length * 0.7);
    }
    return max(2.0, weight);
  }

  static double _digitGroupWeight(String part, bool isIndonesian) {
    final digitCount = part.replaceAll(_nonDigitPattern, '').length;
    if (digitCount <= 1) return 2.0;
    if (digitCount == 2) return 3.5;
    if (digitCount == 3) return 5.2;
    if (digitCount == 4) return isIndonesian ? 7.5 : 5.5;
    return digitCount * (isIndonesian ? 1.85 : 1.5);
  }
}
