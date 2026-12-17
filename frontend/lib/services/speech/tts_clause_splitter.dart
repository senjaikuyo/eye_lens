/// Potongan teks beserta offset karakter awalnya terhadap teks dokumen penuh.
typedef TextSlice = ({String text, int startOffset});

/// Pemecah kalimat dan klausa alami untuk segmen sintesis TTS pendek.
///
/// Alur Baca Suara (TTS):
/// 1. [DocumentAudioPlayer] meminta rencana segmen ke [TtsSegmentPlanner].
/// 2. [TtsSegmentPlanner] mengelompokkan paragraf dan bahasa via [TextLanguageDetector].
/// 3. [TtsClauseSplitter] memecah teks pada batas kalimat -> klausa -> batas kata
///    tanpa membuang atau menggeser offset karakter.
class TtsClauseSplitter {
  static const int maxSentenceWords = 10;
  static const int maxSentenceChars = 85;
  static const int maxHardWords = 13;
  static const int maxHardChars = 115;

  static final RegExp _wordRegex = RegExp(r'\S+');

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

  /// Pecah teks pada batas kalimat, lalu klausa jika panjang, lalu batas kata
  /// bila tetap melebihi batas keras. Tidak membuang atau menggeser karakter.
  static List<TextSlice> splitNaturalClauses(
    String text, {
    required int baseOffset,
  }) {
    final sentences = _splitBySentenceOrNewline(text, baseOffset: baseOffset);
    final result = <TextSlice>[];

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
      for (final clause in _mergeTinySlices(clauses)) {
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

  static List<TextSlice> _splitBySentenceOrNewline(
    String text, {
    required int baseOffset,
  }) {
    final slices = <TextSlice>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      if (!_isSentenceSplitPoint(text, i)) continue;

      var end = i + 1;
      while (end < text.length && _isClosingQuoteOrParen(text[end])) {
        end++;
      }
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

    if (start < text.length) {
      slices.add((
        text: text.substring(start),
        startOffset: baseOffset + start,
      ));
    }
    return slices;
  }

  static bool _isSentenceSplitPoint(String text, int index) {
    final ch = text[index];
    if (ch == '\n') return true;
    if (ch != '.' && ch != '!' && ch != '?') return false;

    final nextIsBoundary =
        index + 1 >= text.length ||
        _isWhitespace(text[index + 1]) ||
        _isClosingQuoteOrParen(text[index + 1]);
    if (!nextIsBoundary) return false;

    if (ch != '.') return true;
    final isNumericDot =
        index > 0 &&
        _isDigit(text[index - 1]) &&
        index + 1 < text.length &&
        _isDigit(text[index + 1]);
    return !isNumericDot && !_endsWithShortAbbreviation(text, index);
  }

  static List<TextSlice> _splitByClausePunctuation(
    String text, {
    required int baseOffset,
  }) {
    final slices = <TextSlice>[];
    var start = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final isClausePunct =
          ch == ',' ||
          ch == ';' ||
          ch == ':' ||
          ch == '\u2014' ||
          ch == '\u2013';
      if (!isClausePunct) continue;

      final nextIsSpace = i + 1 >= text.length || _isWhitespace(text[i + 1]);
      final isNumericComma =
          ch == ',' &&
          i > 0 &&
          _isDigit(text[i - 1]) &&
          i + 1 < text.length &&
          _isDigit(text[i + 1]);
      if (!nextIsSpace || isNumericComma) continue;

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

    if (start < text.length) {
      slices.add((
        text: text.substring(start),
        startOffset: baseOffset + start,
      ));
    }
    return slices;
  }

  /// Gabungkan klausa yang terlalu pendek (1–3 kata) dengan tetangganya selama
  /// gabungan masih dalam batas lembut agar prosodi tidak terputus-putus.
  static List<TextSlice> _mergeTinySlices(List<TextSlice> slices) {
    if (slices.length <= 1) return slices;
    final merged = <TextSlice>[];

    for (final slice in slices) {
      if (merged.isEmpty) {
        merged.add(slice);
        continue;
      }
      final prev = merged.last;
      final isAdjacent = prev.startOffset + prev.text.length == slice.startOffset;
      final combinedText = prev.text + slice.text;
      final hasTinyPart =
          _countWords(prev.text) <= 3 || _countWords(slice.text) <= 3;

      if (isAdjacent && hasTinyPart && _isWithinSoftLimit(combinedText)) {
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

  static List<TextSlice> _splitByWordBudget(
    String text, {
    required int baseOffset,
  }) {
    final matches = _wordRegex.allMatches(text).toList();
    if (matches.isEmpty) return const [];

    final slices = <TextSlice>[];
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

  static bool _isWithinSoftLimit(String s) =>
      s.length <= maxSentenceChars && _countWords(s) <= maxSentenceWords;

  static bool _isWithinHardLimit(String s) =>
      s.length <= maxHardChars && _countWords(s) <= maxHardWords;

  static int _countWords(String s) => _wordRegex.allMatches(s).length;

  static bool _isClosingQuoteOrParen(String ch) =>
      ch == '"' || ch == '\'' || ch == ')' || ch == '\u201D';

  static bool _isWhitespace(String ch) =>
      ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r';

  static bool _isDigit(String ch) {
    final code = ch.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  static bool _endsWithShortAbbreviation(String text, int dotIndex) {
    var wordStart = dotIndex - 1;
    while (wordStart >= 0 && !_isWhitespace(text[wordStart])) {
      wordStart--;
    }
    final token = text.substring(wordStart + 1, dotIndex).toLowerCase();
    return _commonAbbreviations.contains(token);
  }
}
