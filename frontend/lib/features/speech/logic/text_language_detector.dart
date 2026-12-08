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

/// Detektor bahasa 100% offline berbasis stopwords, kosakata domain, morfologi,
/// dan pola ejaan eksklusif untuk membedakan Bahasa Indonesia (`id-ID`) dan
/// Bahasa Inggris (`en-US`).
class TextLanguageDetector {
  static const String indonesianCode = 'id-ID';
  static const String englishCode = 'en-US';

  static final RegExp _wordRegex = RegExp(r"[a-zA-Z]+(?:'[a-zA-Z]+)?");
  static final RegExp _parenRegex = RegExp(r'\([^()\n]{2,}\)');
  static final RegExp _slashSeparatorRegex = RegExp(r'\s*/\s*');

  static const Set<String> _indonesianStopwords = {
    'yang', 'dan', 'di', 'ke', 'dari', 'untuk', 'dengan', 'pada', 'tidak',
    'bukan', 'ini', 'itu', 'atau', 'adalah', 'akan', 'juga', 'bisa', 'dapat',
    'oleh', 'sebagai', 'dalam', 'karena', 'jika', 'bila', 'saat', 'agar',
    'supaya', 'seperti', 'hanya', 'lebih', 'sangat', 'telah', 'sudah',
    'belum', 'masih', 'sedang', 'harus', 'wajib', 'jangan', 'mohon', 'harap',
    'silakan', 'terima', 'kasih', 'simpan', 'jauhkan', 'anak', 'minum',
    'sebelum', 'sesudah', 'setelah', 'makan', 'hari', 'kali', 'sehari',
    'dewasa', 'aturan', 'pakai', 'dosis', 'komposisi', 'indikasi',
    'peringatan', 'perhatian', 'efek', 'samping', 'tanggal', 'kadaluarsa',
    'kedaluwarsa', 'harga', 'jumlah', 'bayar', 'kembali', 'tunai',
    'kembalian', 'kami', 'anda', 'kita', 'mereka', 'saya', 'aku', 'kamu',
    'dia', 'lagi', 'baru', 'lain', 'semua', 'setiap', 'tiap', 'tanpa',
    'antara', 'atas', 'bawah', 'luar', 'ruang', 'tempat', 'sejuk', 'kering',
    'matahari', 'langsung', 'terlindung', 'cahaya', 'suhu', 'dokter',
    'resep', 'obat', 'kapsul', 'sirup', 'botol', 'sendok', 'takar', 'kocok',
    'dahulu', 'hubungi', 'apabila', 'keluhan', 'berlanjut', 'baca',
    'petunjuk', 'penggunaan', 'baik', 'digunakan', 'diproduksi', 'nomor',
    'izin', 'edar', 'halo', 'selamat', 'pagi', 'siang', 'sore', 'malam',
    'buka', 'tutup', 'dorong', 'tarik', 'masuk', 'keluar', 'dunia', 'segera',
    'waktu', 'jam', 'menit', 'bulan', 'tahun', 'orang', 'rumah', 'jalan',
    'kota', 'negara', 'bahasa', 'teks', 'suara', 'gambar', 'layar', 'tombol',
    'halaman', 'pengaturan', 'riwayat', 'bantuan', 'tentang',
    // Kata domain umum Indonesia (mencegah false positive pada judul/struk/label)
    'apotek', 'klinik', 'kantor', 'daftar', 'belanja', 'struk', 'kasir',
    'antrean', 'alamat', 'telepon', 'sakit', 'puskesmas', 'sekolah',
    'kampus', 'ujian', 'jadwal', 'laporan', 'tugas', 'kuliah', 'kerja',
    'karyawan', 'perusahaan', 'pelanggan', 'layanan', 'panduan', 'syarat',
    'ketentuan', 'kebijakan', 'privasi', 'akun', 'profil', 'kata', 'sandi',
    'hapus', 'ubah', 'kirim', 'batal', 'lanjut', 'selesai', 'pengembangan',
    'perangkat', 'lunak', 'spesialis', 'stasiun', 'pos', 'studi', 'resmi',
    'umum', 'utama', 'pusat', 'cabang', 'daerah', 'wilayah', 'provinsi',
    'kabupaten', 'kecamatan', 'kelurahan', 'desa', 'kode', 'biaya', 'diskon',
    'potongan', 'pajak', 'ongkir', 'pengiriman', 'pembayaran', 'pemesanan',
    'pesanan', 'barang', 'produk', 'stok', 'tersedia', 'habis', 'pesan',
    'beli', 'jual', 'sewa', 'gratis', 'perlu', 'ingin', 'selalu', 'sering',
    'depan', 'belakang', 'pasar', 'toko', 'warung', 'gedung', 'lantai',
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
    // Kata domain umum Inggris (judul, teknologi, UI, bisnis, label)
    'software', 'hardware', 'system', 'design', 'cloud', 'network', 'server',
    'client', 'mobile', 'desktop', 'website', 'browser', 'update', 'upgrade',
    'download', 'upload', 'install', 'setup', 'account', 'profile',
    'password', 'username', 'login', 'logout', 'sign', 'register', 'verify',
    'confirm', 'submit', 'cancel', 'delete', 'remove', 'save', 'search',
    'filter', 'share', 'copy', 'paste', 'print', 'send', 'receive', 'reply',
    'forward', 'next', 'previous', 'continue', 'finish', 'skip', 'retry',
    'loading', 'error', 'failed', 'success', 'alert', 'notice', 'terms',
    'privacy', 'policy', 'service', 'services', 'support', 'contact', 'home',
    'dashboard', 'overview', 'report', 'reports', 'summary', 'details',
    'price', 'cost', 'order', 'payment', 'invoice', 'receipt', 'shipping',
    'delivery', 'address', 'phone', 'customer', 'company', 'business',
    'office', 'shop', 'market', 'product', 'products', 'item', 'items',
    'stock', 'available', 'sold', 'free', 'discount', 'sale', 'offer',
    'review', 'rating', 'feedback', 'comment', 'message', 'notification',
    'schedule', 'calendar', 'event', 'meeting', 'project', 'manager', 'team',
    'member', 'user', 'users', 'developer', 'development', 'engineering',
    'engineer', 'science', 'research', 'study', 'course', 'lesson',
    'chapter', 'page', 'book', 'guide', 'tutorial', 'example', 'sample',
    'test', 'result', 'results', 'score', 'level', 'grade', 'class',
    'school', 'college', 'university', 'hospital', 'clinic', 'pharmacy',
    'medicine', 'health', 'safety', 'quality', 'security', 'power',
    'battery', 'charge', 'screen', 'display', 'camera', 'photo', 'image',
    'audio', 'sound', 'volume', 'speed', 'bright', 'dark', 'light', 'theme',
    'size', 'color', 'style', 'font', 'interface', 'computing', 'learning',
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
        idScore >= 2.5 &&
        enScore >= 2.5 &&
        (idScore / enScore) < 2.4 &&
        (enScore / idScore) < 2.4;

    String? detected;
    const double minWinningScore = 2.0;
    const double minZeroOpponentScore = 1.2;
    const double minMargin = 1.5;
    const double minRatio = 1.35;

    if (idScore > 0 && enScore == 0 && idScore >= minZeroOpponentScore) {
      detected = indonesianCode;
    } else if (enScore > 0 && idScore == 0 && enScore >= minZeroOpponentScore) {
      detected = englishCode;
    } else if (idScore >= minWinningScore &&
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
  /// - Teks satu bahasa selalu digabung kembali menjadi 1 segmen utuh.
  /// - Teks multi-baris atau paragraf campuran dipecah di batas baris/kalimat.
  /// - Format bilingual dalam kurung `( ... )` atau garis miring `/` hanya
  ///   dipecah jika kedua sisinya terbukti berbeda bahasa secara tegas.
  static List<LanguageTextSegment> splitIntoLanguageSegments(
    String text, {
    required String fallbackLanguageCode,
  }) {
    if (text.isEmpty) return const [];

    final whole = detect(text);
    final hasLineBreak = text.contains('\n');
    final hasBilingualDelimiters =
        text.contains('(') || text.contains('/');

    if (!whole.isMixed && !hasLineBreak && !hasBilingualDelimiters) {
      return [
        LanguageTextSegment(
          text: text,
          startOffset: 0,
          languageCode: whole.languageCode ?? fallbackLanguageCode,
        ),
      ];
    }

    final baseSlices = _splitOnSentenceOrLineBoundaries(text);
    final resolved = <LanguageTextSegment>[];
    String currentFallback = fallbackLanguageCode;

    for (final slice in baseSlices) {
      final subSegments = _resolveSliceWithBilingualDelimiters(
        slice.text,
        sliceStartOffset: slice.startOffset,
        fallbackLanguage: currentFallback,
      );

      for (final seg in subSegments) {
        currentFallback = seg.languageCode;
        if (resolved.isNotEmpty &&
            resolved.last.languageCode == seg.languageCode &&
            resolved.last.endOffset == seg.startOffset) {
          final prev = resolved.removeLast();
          resolved.add(
            LanguageTextSegment(
              text: prev.text + seg.text,
              startOffset: prev.startOffset,
              languageCode: seg.languageCode,
            ),
          );
        } else {
          resolved.add(seg);
        }
      }
    }

    if (resolved.isEmpty) {
      return [
        LanguageTextSegment(
          text: text,
          startOffset: 0,
          languageCode: whole.languageCode ?? fallbackLanguageCode,
        ),
      ];
    }

    return resolved;
  }

  /// Mengecek apakah satu baris/kalimat mengandung format bilingual seperti
  /// `"Pengembangan Perangkat Lunak (Software Development)"` atau
  /// `"Aturan Pakai / Directions"`. Hanya memecah bila kedua sisi terdeteksi
  /// tegas berbeda bahasa, sehingga tanggal (`12/08/2026`), harga (`Rp 10.000/pcs`),
  /// atau keterangan satu bahasa (`Jl. Sudirman (Depan Pasar)`) tidak terpecah.
  static List<LanguageTextSegment> _resolveSliceWithBilingualDelimiters(
    String sliceText, {
    required int sliceStartOffset,
    required String fallbackLanguage,
  }) {
    // 1. Cek format tanda kurung bilingual: "... ( ... ) ..."
    final parenMatch = _parenRegex.firstMatch(sliceText);
    if (parenMatch != null) {
      final before = sliceText.substring(0, parenMatch.start);
      final inside = sliceText.substring(parenMatch.start, parenMatch.end);
      final after = sliceText.substring(parenMatch.end);

      final beforeLang = detect(before).languageCode;
      final insideLang = detect(inside).languageCode;

      if (beforeLang != null &&
          insideLang != null &&
          beforeLang != insideLang) {
        final out = <LanguageTextSegment>[];
        if (before.isNotEmpty) {
          out.add(
            LanguageTextSegment(
              text: before,
              startOffset: sliceStartOffset,
              languageCode: beforeLang,
            ),
          );
        }
        out.add(
          LanguageTextSegment(
            text: inside,
            startOffset: sliceStartOffset + parenMatch.start,
            languageCode: insideLang,
          ),
        );
        if (after.isNotEmpty) {
          final afterLang = detect(after).languageCode ?? beforeLang;
          out.add(
            LanguageTextSegment(
              text: after,
              startOffset: sliceStartOffset + parenMatch.end,
              languageCode: afterLang,
            ),
          );
        }
        return out;
      }
    }

    // 2. Cek format garis miring bilingual: "Aturan Pakai / Directions"
    final slashMatches = _slashSeparatorRegex.allMatches(sliceText).toList();
    if (slashMatches.length == 1) {
      final slash = slashMatches.first;
      final left = sliceText.substring(0, slash.end);
      final right = sliceText.substring(slash.end);
      final leftLang = detect(left).languageCode;
      final rightLang = detect(right).languageCode;
      if (leftLang != null && rightLang != null && leftLang != rightLang) {
        return [
          LanguageTextSegment(
            text: left,
            startOffset: sliceStartOffset,
            languageCode: leftLang,
          ),
          LanguageTextSegment(
            text: right,
            startOffset: sliceStartOffset + slash.end,
            languageCode: rightLang,
          ),
        ];
      }
    }

    final sliceResult = detect(sliceText);
    return [
      LanguageTextSegment(
        text: sliceText,
        startOffset: sliceStartOffset,
        languageCode: sliceResult.languageCode ?? fallbackLanguage,
      ),
    ];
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
    } else if (word.length >= 6 && word.endsWith('tas')) {
      score += 1.2;
    } else if (word.length >= 6 && word.endsWith('si')) {
      score += 1.0;
    } else if (word.length >= 5 &&
        (word.endsWith('ik') || word.endsWith('if'))) {
      score += 1.0;
    } else if (word.length >= 6 &&
        word.endsWith('is') &&
        !word.endsWith('sis')) {
      score += 0.8;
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

    // Akhiran eksklusif Bahasa Inggris (hampir tidak pernah dipakai di serapan ID).
    if (word.endsWith('tion') ||
        word.endsWith('sion') ||
        word.endsWith('ment') ||
        word.endsWith('ness') ||
        word.endsWith('able') ||
        word.endsWith('ible') ||
        word.endsWith('less') ||
        word.endsWith('ous') ||
        word.endsWith('ght') ||
        word.endsWith('ing') ||
        word.endsWith('ware') ||
        word.endsWith('ship') ||
        word.endsWith('ough') ||
        word.endsWith('ould') ||
        word.endsWith('ity') ||
        word.endsWith('ize') ||
        word.endsWith('ise')) {
      score += 1.5;
    } else if (word.length >= 5 &&
        (word.endsWith('ed') ||
            word.endsWith('ful') ||
            word.endsWith('ive') ||
            word.endsWith('ic') ||
            word.endsWith('ce') ||
            word.endsWith('ge') ||
            word.endsWith('ve') ||
            word.endsWith('cy') ||
            word.endsWith('ry') ||
            word.endsWith('ty') ||
            word.endsWith('ly'))) {
      score += 1.0;
    }

    // Gugus huruf yang hampir tidak ada di ejaan Bahasa Indonesia.
    if (word.contains('th') ||
        word.contains('wh') ||
        word.contains('sh') ||
        word.contains('ch') ||
        word.contains('qu') ||
        word.contains('ck') ||
        word.contains('ph') ||
        word.contains('gh') ||
        word.contains('kn') ||
        word.contains('wr') ||
        word.contains('tch') ||
        word.contains('dge')) {
      score += 1.0;
    }

    // Konsonan ganda di akhir kata khas Inggris (call, press, staff, off).
    if (word.length >= 4 &&
        (word.endsWith('ll') ||
            word.endsWith('ss') ||
            word.endsWith('ff') ||
            word.endsWith('zz') ||
            word.endsWith('tt'))) {
      score += 0.9;
    }

    if (word.contains('ee') ||
        word.contains('oo') ||
        word.contains('ea') ||
        word.contains('ou')) {
      score += 0.6;
    }

    return score;
  }
}
