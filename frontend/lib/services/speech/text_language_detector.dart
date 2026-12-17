import 'package:eye_lens/services/speech/text_language_lexicon.dart';

export 'package:eye_lens/services/speech/text_language_lexicon.dart';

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
///
/// Alur Baca Suara (TTS):
/// 1. [TtsSegmentPlanner] / [TtsService] memanggil [TextLanguageDetector].
/// 2. [TextLanguageLexicon] menyediakan daftar kata dan skor morfologi offline.
/// 3. Hasil [LanguageTextSegment] dipakai memilih suara TTS `id-ID` / `en-US`.
class TextLanguageDetector {
  static const String indonesianCode = 'id-ID';
  static const String englishCode = 'en-US';

  static final RegExp _wordRegex = RegExp(r"[a-zA-Z]+(?:'[a-zA-Z]+)?");
  static final RegExp _parenRegex = RegExp(r'\([^()\n]{2,}\)');
  static final RegExp _slashSeparatorRegex = RegExp(r'\s*/\s*');

  /// Menganalisis skor Bahasa Indonesia dan Bahasa Inggris pada [text].
  static LanguageDetectionResult detect(String text) {
    var idScore = 0.0;
    var enScore = 0.0;
    var wordCount = 0;

    for (final match in _wordRegex.allMatches(text)) {
      final raw = match.group(0);
      if (raw == null || raw.length < 2) continue;

      final word = raw.toLowerCase();
      wordCount++;

      if (TextLanguageLexicon.englishContractions.contains(word)) {
        enScore += 3.5;
        continue;
      }

      final isIdStop = TextLanguageLexicon.indonesianStopwords.contains(word);
      final isEnStop = TextLanguageLexicon.englishStopwords.contains(word);

      if (isIdStop && !isEnStop) {
        idScore += 3.0;
        continue;
      }
      if (isEnStop && !isIdStop) {
        enScore += 3.0;
        continue;
      }

      if (word.length >= 4) {
        idScore += TextLanguageLexicon.scoreIndonesianMorphology(word);
        enScore += TextLanguageLexicon.scoreEnglishMorphology(word);
      }
    }

    final isMixed = idScore >= 2.5 &&
        enScore >= 2.5 &&
        (idScore / enScore) < 2.4 &&
        (enScore / idScore) < 2.4;

    return LanguageDetectionResult(
      languageCode: _resolveWinningLanguage(idScore, enScore),
      indonesianScore: idScore,
      englishScore: enScore,
      wordCount: wordCount,
      isMixed: isMixed,
    );
  }

  static String? _resolveWinningLanguage(double idScore, double enScore) {
    const minWinningScore = 2.0;
    const minZeroOpponentScore = 1.2;
    const minMargin = 1.5;
    const minRatio = 1.35;

    if (idScore > 0 && enScore == 0 && idScore >= minZeroOpponentScore) {
      return indonesianCode;
    }
    if (enScore > 0 && idScore == 0 && enScore >= minZeroOpponentScore) {
      return englishCode;
    }
    final isIdWin = idScore >= minWinningScore &&
        idScore - enScore >= minMargin &&
        idScore >= enScore * minRatio;
    if (isIdWin) return indonesianCode;
    final isEnWin = enScore >= minWinningScore &&
        enScore - idScore >= minMargin &&
        enScore >= idScore * minRatio;
    if (isEnWin) return englishCode;
    return null;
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
    final hasBilingualDelimiters = text.contains('(') || text.contains('/');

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
    var currentFallback = fallbackLanguageCode;

    for (final slice in baseSlices) {
      final subSegments = _resolveSliceWithBilingualDelimiters(
        slice.text,
        sliceStartOffset: slice.startOffset,
        fallbackLanguage: currentFallback,
      );

      for (final seg in subSegments) {
        currentFallback = seg.languageCode;
        _appendOrMergeSegment(resolved, seg);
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

  static void _appendOrMergeSegment(
    List<LanguageTextSegment> resolved,
    LanguageTextSegment seg,
  ) {
    if (resolved.isNotEmpty &&
        resolved.last.languageCode == seg.languageCode &&
        resolved.last.endOffset == seg.startOffset) {
      final prev = resolved.removeLast();
      resolved.add(LanguageTextSegment(
        text: prev.text + seg.text,
        startOffset: prev.startOffset,
        languageCode: seg.languageCode,
      ));
      return;
    }
    resolved.add(seg);
  }

  /// Mengecek apakah satu baris/kalimat mengandung format bilingual seperti
  /// `"Pengembangan Perangkat Lunak (Software Development)"` atau
  /// `"Aturan Pakai / Directions"`.
  static List<LanguageTextSegment> _resolveSliceWithBilingualDelimiters(
    String sliceText, {
    required int sliceStartOffset,
    required String fallbackLanguage,
  }) {
    final parenSegments = _trySplitParenBilingual(sliceText, sliceStartOffset);
    if (parenSegments != null) return parenSegments;

    final slashSegments = _trySplitSlashBilingual(sliceText, sliceStartOffset);
    if (slashSegments != null) return slashSegments;

    final sliceResult = detect(sliceText);
    return [
      LanguageTextSegment(
        text: sliceText,
        startOffset: sliceStartOffset,
        languageCode: sliceResult.languageCode ?? fallbackLanguage,
      ),
    ];
  }

  static List<LanguageTextSegment>? _trySplitParenBilingual(
    String sliceText,
    int sliceStartOffset,
  ) {
    final parenMatch = _parenRegex.firstMatch(sliceText);
    if (parenMatch == null) return null;

    final before = sliceText.substring(0, parenMatch.start);
    final inside = sliceText.substring(parenMatch.start, parenMatch.end);
    final after = sliceText.substring(parenMatch.end);

    final beforeLang = detect(before).languageCode;
    final insideLang = detect(inside).languageCode;
    if (beforeLang == null || insideLang == null || beforeLang == insideLang) {
      return null;
    }

    final out = <LanguageTextSegment>[
      if (before.isNotEmpty)
        LanguageTextSegment(
          text: before,
          startOffset: sliceStartOffset,
          languageCode: beforeLang,
        ),
      LanguageTextSegment(
        text: inside,
        startOffset: sliceStartOffset + parenMatch.start,
        languageCode: insideLang,
      ),
      if (after.isNotEmpty)
        LanguageTextSegment(
          text: after,
          startOffset: sliceStartOffset + parenMatch.end,
          languageCode: detect(after).languageCode ?? beforeLang,
        ),
    ];
    return out;
  }

  static List<LanguageTextSegment>? _trySplitSlashBilingual(
    String sliceText,
    int sliceStartOffset,
  ) {
    final slashMatches = _slashSeparatorRegex.allMatches(sliceText).toList();
    if (slashMatches.length != 1) return null;

    final slash = slashMatches.first;
    final left = sliceText.substring(0, slash.end);
    final right = sliceText.substring(slash.end);
    final leftLang = detect(left).languageCode;
    final rightLang = detect(right).languageCode;
    if (leftLang == null || rightLang == null || leftLang == rightLang) {
      return null;
    }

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

  static List<({String text, int startOffset})> _splitOnSentenceOrLineBoundaries(
    String text,
  ) {
    final slices = <({String text, int startOffset})>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final isLineBreak = ch == '\n';
      final nextChar = i + 1 < text.length ? text[i + 1] : null;
      final isSentenceEnd = (ch == '.' || ch == '!' || ch == '?') &&
          (nextChar == null || nextChar == ' ' || nextChar == '\t' || nextChar == '\n');

      if (!isLineBreak && !isSentenceEnd) continue;

      var end = i + 1;
      while (end < text.length && (text[end] == ' ' || text[end] == '\t')) {
        end++;
      }
      slices.add((text: text.substring(start, end), startOffset: start));
      start = end;
      i = end - 1;
    }

    if (start < text.length) {
      slices.add((text: text.substring(start), startOffset: start));
    }
    return slices;
  }
}
