/// Segmen teks dengan offset karakter eksak dan kode bahasa TTS target.
class LanguageTextSegment {
  final String text;
  final int startOffset;
  final String languageCode;

  const LanguageTextSegment({
    required this.text,
    required this.startOffset,
    required this.languageCode,
  });

  int get endOffset => startOffset + text.length;
}

/// Hasil analisis deteksi bahasa offline (Indonesia vs Inggris).
class LanguageDetectionResult {
  /// `'id-ID'`, `'en-US'`, atau `null` bila teks terlalu pendek/ambigu.
  final String? languageCode;
  final double indonesianScore;
  final double englishScore;
  final int wordCount;

  /// Bernilai `true` bila satu blok teks mengandung sinyal kuat kedua bahasa
  /// sekaligus (mis. label kemasan obat dua bahasa dalam satu paragraf).
  final bool isMixed;

  const LanguageDetectionResult({
    required this.languageCode,
    required this.indonesianScore,
    required this.englishScore,
    required this.wordCount,
    required this.isMixed,
  });
}

/// Detektor bahasa 100% offline berbasis stopwords, morfologi, dan pola ejaan
/// untuk membedakan teks Bahasa Indonesia (`id-ID`) dan Bahasa Inggris (`en-US`).
class TextLanguageDetector {
  static const String indonesianCode = 'id-ID';
  static const String englishCode = 'en-US';

  static final RegExp _wordRegex = RegExp(r"[a-zA-Z]+(?:'[a-zA-Z]+)?");

  static const Set<String> _indonesianStopwords = {
    'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'dengan', 'pada', 'tidak',
    'ini', 'itu', 'atau', 'adalah', 'akan', 'juga', 'bisa', 'dapat', 'oleh',
    'sebagai', 'dalam', 'karena', 'jika', 'bila', 'saat', 'agar', 'supaya',
    'seperti', 'hanya', 'lebih', 'sangat', 'telah', 'sudah', 'belum', 'masih',
    'harus', 'wajib', 'jangan', 'mohon', 'silakan', 'terima', 'kasih',
    'simpan', 'jauhkan', 'anak', 'minum', 'sebelum', 'sesudah', 'setelah',
    'makan', 'hari', 'kali', 'sehari', 'dewasa', 'aturan', 'pakai', 'dosis',
    'komposisi', 'indikasi', 'peringatan', 'perhatian', 'efek', 'samping',
    'tanggal', 'kadaluarsa', 'kedaluwarsa', 'harga', 'jumlah', 'bayar',
    'kembali', 'tunai', 'kembalian', 'kami', 'anda', 'kita', 'mereka',
    'saya', 'aku', 'kamu', 'dia', 'lagi', 'baru', 'lain', 'semua', 'setiap',
    'tiap', 'tanpa', 'antara', 'atas', 'bawah', 'luar', 'ruang', 'tempat',
    'sejuk', 'kering', 'matahari', 'langsung', 'terlindung', 'cahaya',
    'suhu', 'dokter', 'resep', 'obat', 'kapsul', 'sirup', 'botol', 'sendok',
    'takar', 'kocok', 'dahulu', 'hubungi', 'apabila', 'keluhan', 'berlanjut',
    'baca', 'petunjuk', 'penggunaan', 'baik', 'digunakan', 'diproduksi',
    'nomor', 'izin', 'edar', 'halo', 'selamat', 'pagi', 'siang', 'sore',
    'malam', 'buka', 'tutup', 'dorong', 'tarik', 'masuk', 'keluar', 'dunia',
    'segera', 'waktu', 'jam', 'menit', 'bulan', 'tahun', 'orang', 'rumah',
    'jalan', 'kota', 'negara', 'bahasa', 'teks', 'suara', 'gambar', 'layar',
    'tombol', 'halaman', 'pengaturan', 'riwayat', 'bantuan', 'tentang',
  };

  static const Set<String> _englishStopwords = {
    'the', 'and', 'of', 'to', 'in', 'is', 'it', 'that', 'for', 'you', 'was',
    'with', 'on', 'are', 'as', 'be', 'at', 'this', 'have', 'from', 'or',
    'by', 'not', 'but', 'what', 'all', 'were', 'we', 'when', 'your', 'can',
    'there', 'use', 'an', 'each', 'which', 'she', 'do', 'how', 'their',
    'if', 'will', 'up', 'other', 'about', 'out', 'many', 'then', 'them',
    'these', 'so', 'some', 'her', 'would', 'make', 'like', 'into', 'has',
    'more', 'write', 'see', 'number', 'way', 'could', 'people', 'my',
    'than', 'first', 'water', 'been', 'called', 'who', 'its', 'now', 'find',
    'long', 'down', 'day', 'did', 'get', 'come', 'made', 'may', 'part',
    'keep', 'reach', 'children', 'store', 'cool', 'dry', 'place', 'away',
    'direct', 'sunlight', 'temperature', 'below', 'above', 'take', 'tablets',
    'capsule', 'capsules', 'daily', 'before', 'after', 'meal', 'meals',
    'dosage', 'directions', 'warning', 'warnings', 'caution', 'ingredients',
    'active', 'inactive', 'adults', 'consult', 'doctor', 'physician',
    'shake', 'well', 'please', 'thank', 'thanks', 'hello', 'welcome',
    'open', 'close', 'push', 'pull', 'exit', 'enter', 'yesterday', 'today',
    'tomorrow', 'only', 'under', 'over', 'between', 'through', 'during',
    'without', 'must', 'should', 'shall', 'does', 'done', 'having', 'being',
    'here', 'where', 'why', 'very', 'also', 'just', 'most', 'such', 'much',
    'both', 'few', 'own', 'same', 'too', 'every', 'any', 'our', 'they',
    'him', 'his', 'because', 'while', 'until', 'unless', 'world', 'read',
    'text', 'voice', 'language', 'settings', 'history', 'help', 'back',
  };

  static const Set<String> _englishContractions = {
    "don't", "can't", "won't", "it's", "you're", "we're", "they're",
    "isn't", "aren't", "doesn't", "didn't", "haven't", "hasn't", "wouldn't",
    "shouldn't", "couldn't", "i'm", "i've", "i'll", "that's", "there's",
    "what's", "let's", "he's", "she's",
  };

  /// Menganalisis skor Bahasa Indonesia dan Bahasa Inggris pada [text].
  static LanguageDetectionResult detect(String text) {
    final matches = _wordRegex.allMatches(text);
    double idScore = 0.0;
    double enScore = 0.0;
    int wordCount = 0;

    for (final match in matches) {
      final raw = match.group(0);
      if (raw == null || raw.isEmpty) continue;
      final word = raw.toLowerCase();
      // Abaikan 1 huruf tunggal agar inisial/bullet tidak memengaruhi skor.
      if (word.length < 2) continue;

      wordCount++;

      if (_englishContractions.contains(word)) {
        enScore += 3.5;
        continue;
      }

      final isIdStop = _indonesianStopwords.contains(word);
      final isEnStop = _englishStopwords.contains(word);

      if (isIdStop && !isEnStop) {
        idScore += 3.0;
        continue;
      }
      if (isEnStop && !isIdStop) {
        enScore += 3.0;
        continue;
      }

      if (word.length >= 4) {
        idScore += _scoreIndonesianMorphology(word);
        enScore += _scoreEnglishMorphology(word);
      }
    }

    final bool isMixed =
        idScore >= 4.0 &&
        enScore >= 4.0 &&
        (idScore / enScore) < 2.2 &&
        (enScore / idScore) < 2.2;

    String? detected;
    const double minWinningScore = 2.0;
    const double minMargin = 1.5;
    const double minRatio = 1.35;

    if (idScore >= minWinningScore &&
        idScore - enScore >= minMargin &&
        idScore >= enScore * minRatio) {
      detected = indonesianCode;
    } else if (enScore >= minWinningScore &&
        enScore - idScore >= minMargin &&
        enScore >= idScore * minRatio) {
      detected = englishCode;
    }

    return LanguageDetectionResult(
      languageCode: detected,
      indonesianScore: idScore,
      englishScore: enScore,
      wordCount: wordCount,
      isMixed: isMixed,
    );
  }

  /// Mengembalikan `'id-ID'` atau `'en-US'` dengan fallback bila ambigu.
  static String resolveLanguage(
    String text, {
    required String fallbackLanguageCode,
  }) {
    final result = detect(text);
    return result.languageCode ?? fallbackLanguageCode;
  }

  /// Memecah teks menjadi segmen bahasa dengan mempertahankan setiap karakter
  /// dan offset eksaknya (aman untuk highlight kata dan seek).
  ///
  /// Untuk teks satu bahasa, mengembalikan tepat 1 segmen tanpa pemecahan.
  /// Untuk paragraf campuran ID+EN (mis. label kemasan obat), memecah di batas
  /// baris/kalimat lalu menggabungkan segmen berurutan yang berbahasa sama.
  static List<LanguageTextSegment> splitIntoLanguageSegments(
    String text, {
    required String fallbackLanguageCode,
  }) {
    if (text.isEmpty) return const [];

    final whole = detect(text);
    if (!whole.isMixed) {
      return [
        LanguageTextSegment(
          text: text,
          startOffset: 0,
          languageCode: whole.languageCode ?? fallbackLanguageCode,
        ),
      ];
    }

    final rawSlices = _splitOnSentenceOrLineBoundaries(text);
    if (rawSlices.length <= 1) {
      return [
        LanguageTextSegment(
          text: text,
          startOffset: 0,
          languageCode: whole.languageCode ?? fallbackLanguageCode,
        ),
      ];
    }

    final resolved = <LanguageTextSegment>[];
    String currentFallback = fallbackLanguageCode;

    for (final slice in rawSlices) {
      final sliceResult = detect(slice.text);
      final lang = sliceResult.languageCode ?? currentFallback;
      if (sliceResult.languageCode != null) {
        currentFallback = sliceResult.languageCode!;
      }

      if (resolved.isNotEmpty && resolved.last.languageCode == lang) {
        final prev = resolved.removeLast();
        resolved.add(
          LanguageTextSegment(
            text: prev.text + slice.text,
            startOffset: prev.startOffset,
            languageCode: lang,
          ),
        );
      } else {
        resolved.add(
          LanguageTextSegment(
            text: slice.text,
            startOffset: slice.startOffset,
            languageCode: lang,
          ),
        );
      }
    }

    return resolved;
  }

  static List<({String text, int startOffset})> _splitOnSentenceOrLineBoundaries(
    String text,
  ) {
    final slices = <({String text, int startOffset})>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final isLineBreak = ch == '\n';
      final isSentenceEnd =
          (ch == '.' || ch == '!' || ch == '?') &&
          (i + 1 >= text.length ||
              text[i + 1] == ' ' ||
              text[i + 1] == '\t' ||
              text[i + 1] == '\n');

      if (isLineBreak || isSentenceEnd) {
        var end = i + 1;
        while (end < text.length && (text[end] == ' ' || text[end] == '\t')) {
          end++;
        }
        slices.add((text: text.substring(start, end), startOffset: start));
        start = end;
        i = end - 1;
      }
    }

    if (start < text.length) {
      slices.add((text: text.substring(start), startOffset: start));
    }

    return slices;
  }

  static double _scoreIndonesianMorphology(String word) {
    double score = 0.0;

    if (word.startsWith('meng') ||
        word.startsWith('meny') ||
        word.startsWith('peng') ||
        word.startsWith('peny')) {
      score += 1.5;
    } else if (word.startsWith('ber') ||
        word.startsWith('ter') ||
        word.startsWith('mem') ||
        word.startsWith('men') ||
        word.startsWith('per')) {
      score += 0.8;
    }

    if (word.endsWith('nya') ||
        word.endsWith('kan') ||
        word.endsWith('lah') ||
        word.endsWith('kah')) {
      score += 1.5;
    }

    if (word.contains('ny') || word.contains('kh') || word.contains('sy')) {
      score += 1.0;
    }

    if (word.contains('ng') && !word.endsWith('ing')) {
      score += 0.8;
    }

    return score;
  }

  static double _scoreEnglishMorphology(String word) {
    double score = 0.0;

    if (word.endsWith('tion') ||
        word.endsWith('sion') ||
        word.endsWith('ment') ||
        word.endsWith('ness') ||
        word.endsWith('able') ||
        word.endsWith('ible') ||
        word.endsWith('less') ||
        word.endsWith('ous') ||
        word.endsWith('ght') ||
        word.endsWith('ing')) {
      score += 1.5;
    } else if (word.length >= 5 &&
        (word.endsWith('ed') || word.endsWith('ful') || word.endsWith('ive'))) {
      score += 0.8;
    }

    if (word.contains('th') ||
        word.contains('wh') ||
        word.contains('sh') ||
        word.contains('ch') ||
        word.contains('qu') ||
        word.contains('ck') ||
        word.contains('tch') ||
        word.contains('dge')) {
      score += 1.0;
    }

    if (word.contains('ee') || word.contains('oo') || word.contains('ea')) {
      score += 0.6;
    }

    return score;
  }
}
