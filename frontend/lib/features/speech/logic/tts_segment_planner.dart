import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';
import 'package:eye_lens/features/speech/logic/tts_text_chunker.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Satu segmen kalimat/klausa yang siap disintesis oleh mesin TTS native
/// dengan indeks karakter eksak terhadap teks dokumen lengkap.
class PlannedTtsSegment {
  final int index;
  final String text;
  final int charStart;
  final int charEnd;
  final String languageCode;
  final int pauseAfterMs;

  const PlannedTtsSegment({
    required this.index,
    required this.text,
    required this.charStart,
    required this.charEnd,
    required this.languageCode,
    this.pauseAfterMs = 0,
  });

  PlannedTtsSegment copyWith({
    int? index,
    int? pauseAfterMs,
  }) {
    return PlannedTtsSegment(
      index: index ?? this.index,
      text: text,
      charStart: charStart,
      charEnd: charEnd,
      languageCode: languageCode,
      pauseAfterMs: pauseAfterMs ?? this.pauseAfterMs,
    );
  }

  Map<String, Object> toChannelMap() => {
    'index': index,
    'text': text,
    'charStart': charStart,
    'charEnd': charEnd,
    'languageCode': languageCode,
    'pauseAfterMs': pauseAfterMs,
  };
}

/// Memecah dokumen menjadi segmen alami (paragraf -> bahasa -> kalimat -> klausa)
/// agar:
/// 1. Intonasi/prosodi TTS tetap alami seperti membaca normal;
/// 2. Setiap segmen berdurasi pendek (~1.5–4.5 detik) sehingga batas waktu
///    sinkronisasi kata terkunci akurat dari WAV asli dan drift tidak menumpuk;
/// 3. Offset karakter `charStart..charEnd` 100% persis terhadap teks penuh.
class TtsSegmentPlanner {
  static const int maxSentenceWords = 15;
  static const int maxSentenceChars = 120;
  static const int maxHardWords = 18;
  static const int maxHardChars = 160;

  static final RegExp _wordRegex = RegExp(r'\S+');

  static List<PlannedTtsSegment> plan({
    required String text,
    FormattedTextResult? formattedResult,
    required TtsLanguageMode languageMode,
    required String uiLanguageCode,
    int paragraphPauseMs = TextFormatterConfig.paragraphPauseMs,
  }) {
    if (text.trim().isEmpty) return const [];

    final normalizedUiLang = uiLanguageCode.toLowerCase().startsWith('en')
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;

    // Fallback awal memakai bahasa dominan dokumen (bila jelas) agar judul
    // pendek / angka di awal halaman berbahasa Inggris tidak ikut bahasa UI.
    // Untuk paragraf berikutnya yang ambigu, tetap mewarisi paragraf sebelumnya.
    final documentDominantLang = languageMode == TtsLanguageMode.auto
        ? TextLanguageDetector.detect(text).languageCode
        : null;

    String fallbackLang = switch (languageMode) {
      TtsLanguageMode.indonesian => TextLanguageDetector.indonesianCode,
      TtsLanguageMode.english => TextLanguageDetector.englishCode,
      TtsLanguageMode.auto => documentDominantLang ?? normalizedUiLang,
    };

    final paragraphs = _extractParagraphSpans(text, formattedResult);
    if (paragraphs.isEmpty) return const [];

    final planned = <PlannedTtsSegment>[];

    for (var pIdx = 0; pIdx < paragraphs.length; pIdx++) {
      final para = paragraphs[pIdx];
      if (para.text.trim().isEmpty) continue;

      final paraStartCount = planned.length;
      final langSpans = _resolveLanguageSpans(
        para.text,
        baseOffset: para.startOffset,
        languageMode: languageMode,
        fallbackLanguage: fallbackLang,
      );

      for (final langSpan in langSpans) {
        if (langSpan.text.trim().isEmpty) continue;
        fallbackLang = langSpan.languageCode;

        final subSlices = _splitNaturalClauses(
          langSpan.text,
          baseOffset: langSpan.startOffset,
        );
        for (final slice in subSlices) {
          if (slice.text.trim().isEmpty) continue;
          // Jaring pengaman panjang maksimum Android TTS
          final safeParts = TtsTextChunker.split(slice.text);
          var runningOffset = slice.startOffset;
          for (final part in safeParts) {
            if (part.trim().isNotEmpty) {
              planned.add(
                PlannedTtsSegment(
                  index: planned.length,
                  text: part,
                  charStart: runningOffset,
                  charEnd: runningOffset + part.length,
                  languageCode: langSpan.languageCode,
                ),
              );
            }
            runningOffset += part.length;
          }
        }
      }

      // Beri jeda antar paragraf pada segmen terakhir paragraf ini
      final isLastParagraph = pIdx == paragraphs.length - 1;
      if (!isLastParagraph &&
          paragraphPauseMs > 0 &&
          planned.length > paraStartCount) {
        final lastIdx = planned.length - 1;
        planned[lastIdx] = planned[lastIdx].copyWith(
          pauseAfterMs: paragraphPauseMs,
        );
      }
    }

    // Pastikan segmen terakhir dokumen tidak memiliki jeda menggantung
    if (planned.isNotEmpty && planned.last.pauseAfterMs > 0) {
      planned[planned.length - 1] = planned.last.copyWith(pauseAfterMs: 0);
    }

    return planned;
  }

  static List<({String text, int startOffset})> _extractParagraphSpans(
    String text,
    FormattedTextResult? formattedResult,
  ) {
    if (formattedResult != null &&
        formattedResult.paragraphs.isNotEmpty &&
        formattedResult.fullText == text) {
      return [
        for (final p in formattedResult.paragraphs)
          if (p.startIndex >= 0 &&
              p.endIndex <= text.length &&
              p.endIndex > p.startIndex)
            (
              text: text.substring(p.startIndex, p.endIndex),
              startOffset: p.startIndex,
            ),
      ];
    }

    // Mode teks mentah: pecah per blok baris/paragraf yang dipisah baris kosong
    // atau newline tunggal agar tetap menjaga jeda alami.
    final spans = <({String text, int startOffset})>[];
    var start = 0;
    while (start < text.length) {
      final nl = text.indexOf('\n', start);
      if (nl == -1) {
        final chunk = text.substring(start);
        if (chunk.trim().isNotEmpty) {
          spans.add((text: chunk, startOffset: start));
        }
        break;
      }
      final chunk = text.substring(start, nl);
      if (chunk.trim().isNotEmpty) {
        spans.add((text: chunk, startOffset: start));
      }
      start = nl + 1;
    }
    return spans;
  }

  static List<LanguageTextSegment> _resolveLanguageSpans(
    String text, {
    required int baseOffset,
    required TtsLanguageMode languageMode,
    required String fallbackLanguage,
  }) {
    if (languageMode != TtsLanguageMode.auto) {
      final forced = languageMode == TtsLanguageMode.english
          ? TextLanguageDetector.englishCode
          : TextLanguageDetector.indonesianCode;
      return [
        LanguageTextSegment(
          text: text,
          startOffset: baseOffset,
          languageCode: forced,
        ),
      ];
    }

    final detected = TextLanguageDetector.splitIntoLanguageSegments(
      text,
      fallbackLanguageCode: fallbackLanguage,
    );
    return [
      for (final seg in detected)
        LanguageTextSegment(
          text: seg.text,
          startOffset: baseOffset + seg.startOffset,
          languageCode: seg.languageCode,
        ),
    ];
  }

  /// Pecah teks pada batas kalimat, lalu klausa jika panjang, lalu batas kata
  /// bila tetap melebihi batas keras. Tidak membuang atau menggeser karakter.
  static List<({String text, int startOffset})> _splitNaturalClauses(
    String text, {
    required int baseOffset,
  }) {
    final sentences = _splitBySentenceOrNewline(text, baseOffset: baseOffset);
    final result = <({String text, int startOffset})>[];

    for (final sentence in sentences) {
      if (sentence.text.trim().isEmpty) continue;
      if (_isWithinSoftLimit(sentence.text)) {
        result.add(sentence);
        continue;
      }

      final clauses = _splitByClausePunctuation(
        sentence.text,
        baseOffset: sentence.startOffset,
      );
      final mergedClauses = _mergeTinySlices(clauses);

      for (final clause in mergedClauses) {
        if (clause.text.trim().isEmpty) continue;
        if (_isWithinHardLimit(clause.text)) {
          result.add(clause);
        } else {
          result.addAll(
            _splitByWordBudget(clause.text, baseOffset: clause.startOffset),
          );
        }
      }
    }

    return result;
  }

  static List<({String text, int startOffset})> _splitBySentenceOrNewline(
    String text, {
    required int baseOffset,
  }) {
    final slices = <({String text, int startOffset})>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final isNewline = ch == '\n';
      final isSentencePunct = ch == '.' || ch == '!' || ch == '?';
      final nextIsBoundary =
          i + 1 >= text.length ||
          _isWhitespace(text[i + 1]) ||
          text[i + 1] == '"' ||
          text[i + 1] == '\'' ||
          text[i + 1] == ')' ||
          text[i + 1] == '”';

      // Hindari memecah angka desimal/ribuan (mis. "150.000", "3.5") atau
      // singkatan sangat pendek (mis. "dr.", "Jl.", "No.")
      final isLikelyAbbreviationOrNumber =
          ch == '.' &&
          ((i > 0 && _isDigit(text[i - 1]) && i + 1 < text.length && _isDigit(text[i + 1])) ||
              _endsWithShortAbbreviation(text, i));

      if (isNewline ||
          (isSentencePunct && nextIsBoundary && !isLikelyAbbreviationOrNumber)) {
        var end = i + 1;
        // Ikutkan tanda kutip/kurung penutup yang menempel
        while (end < text.length &&
            (text[end] == '"' ||
                text[end] == '\'' ||
                text[end] == ')' ||
                text[end] == '”')) {
          end++;
        }
        // Ikutkan spasi horizontal trailing agar offset berikutnya tepat di awal kalimat baru
        while (end < text.length && (text[end] == ' ' || text[end] == '\t')) {
          end++;
        }
        slices.add((
          text: text.substring(start, end),
          startOffset: baseOffset + start,
        ));
        start = end;
        i = end - 1;
      }
    }

    if (start < text.length) {
      slices.add((
        text: text.substring(start),
        startOffset: baseOffset + start,
      ));
    }
    return slices;
  }

  static List<({String text, int startOffset})> _splitByClausePunctuation(
    String text, {
    required int baseOffset,
  }) {
    final slices = <({String text, int startOffset})>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final isClausePunct =
          ch == ',' || ch == ';' || ch == ':' || ch == '—' || ch == '–';
      final nextIsSpace = i + 1 >= text.length || _isWhitespace(text[i + 1]);
      // Hindari memotong angka berkoma (mis. "3,5" atau "1,000")
      final isNumericComma =
          ch == ',' &&
          i > 0 &&
          _isDigit(text[i - 1]) &&
          i + 1 < text.length &&
          _isDigit(text[i + 1]);

      if (isClausePunct && nextIsSpace && !isNumericComma) {
        var end = i + 1;
        while (end < text.length && (text[end] == ' ' || text[end] == '\t')) {
          end++;
        }
        slices.add((
          text: text.substring(start, end),
          startOffset: baseOffset + start,
        ));
        start = end;
        i = end - 1;
      }
    }

    if (start < text.length) {
      slices.add((
        text: text.substring(start),
        startOffset: baseOffset + start,
      ));
    }
    return slices;
  }

  /// Gabungkan klausa yang terlalu pendek (1-2 kata) dengan tetangganya selama
  /// gabungan masih dalam batas lembut agar prosodi tidak terputus-putus.
  static List<({String text, int startOffset})> _mergeTinySlices(
    List<({String text, int startOffset})> slices,
  ) {
    if (slices.length <= 1) return slices;
    final merged = <({String text, int startOffset})>[];

    for (final slice in slices) {
      if (merged.isEmpty) {
        merged.add(slice);
        continue;
      }
      final prev = merged.last;
      final isAdjacent = prev.startOffset + prev.text.length == slice.startOffset;
      final combinedText = prev.text + slice.text;
      final prevWords = _countWords(prev.text);
      final sliceWords = _countWords(slice.text);
      if (isAdjacent &&
          (prevWords <= 3 || sliceWords <= 3) &&
          _isWithinSoftLimit(combinedText)) {
        merged[merged.length - 1] = (
          text: combinedText,
          startOffset: prev.startOffset,
        );
      } else {
        merged.add(slice);
      }
    }
    return merged;
  }

  static List<({String text, int startOffset})> _splitByWordBudget(
    String text, {
    required int baseOffset,
  }) {
    final matches = _wordRegex.allMatches(text).toList();
    if (matches.isEmpty) return const [];

    final slices = <({String text, int startOffset})>[];
    var chunkStartChar = 0;
    var wordsInChunk = 0;

    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final candidateLen = m.end - chunkStartChar;
      if (wordsInChunk > 0 &&
          (wordsInChunk >= maxSentenceWords || candidateLen > maxHardChars)) {
        final cutEnd = matches[i - 1].end;
        slices.add((
          text: text.substring(chunkStartChar, cutEnd),
          startOffset: baseOffset + chunkStartChar,
        ));
        chunkStartChar = m.start;
        wordsInChunk = 0;
      }
      wordsInChunk++;
    }

    if (chunkStartChar < text.length) {
      slices.add((
        text: text.substring(chunkStartChar),
        startOffset: baseOffset + chunkStartChar,
      ));
    }
    return slices;
  }

  static bool _isWithinSoftLimit(String s) {
    return s.length <= maxSentenceChars && _countWords(s) <= maxSentenceWords;
  }

  static bool _isWithinHardLimit(String s) {
    return s.length <= maxHardChars && _countWords(s) <= maxHardWords;
  }

  static int _countWords(String s) => _wordRegex.allMatches(s).length;

  static bool _isWhitespace(String ch) =>
      ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r';

  static bool _isDigit(String ch) {
    final code = ch.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  static const Set<String> _commonAbbreviations = {
    'dr',
    'mr',
    'mrs',
    'ms',
    'prof',
    'jl',
    'no',
    'hlm',
    'hal',
    'st',
    'pt',
    'cv',
    'rp',
    'dsb',
    'dll',
    'dkk',
    'yth',
    's.d',
    'a.n',
    'u.p',
  };

  static bool _endsWithShortAbbreviation(String text, int dotIndex) {
    var wordStart = dotIndex - 1;
    while (wordStart >= 0 && !_isWhitespace(text[wordStart])) {
      wordStart--;
    }
    final token = text.substring(wordStart + 1, dotIndex).toLowerCase();
    return _commonAbbreviations.contains(token);
  }
}
