import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_clause_splitter.dart';
import 'package:eye_lens/services/speech/tts_service.dart';
import 'package:eye_lens/services/speech/tts_text_chunker.dart';

export 'package:eye_lens/services/speech/tts_clause_splitter.dart';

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

/// Memecah dokumen menjadi segmen alami (paragraf -> bahasa -> kalimat -> klausa).
///
/// Alur Baca Suara (TTS):
/// 1. [DocumentAudioPlayer] memanggil [TtsSegmentPlanner.plan] sebelum sintesis.
/// 2. [TextLanguageDetector] menentukan bahasa tiap paragraf/segmen bilingual.
/// 3. [TtsClauseSplitter] memecah kalimat panjang menjadi klausa pendek (~1.5–4.5 dtk)
///    dengan offset karakter `charStart..charEnd` 100% persis terhadap teks penuh.
/// 4. [TtsAudioSynthesizer] mensintesis daftar [PlannedTtsSegment] ke WAV offline.
class TtsSegmentPlanner {
  static const int maxSentenceWords = TtsClauseSplitter.maxSentenceWords;
  static const int maxSentenceChars = TtsClauseSplitter.maxSentenceChars;
  static const int maxHardWords = TtsClauseSplitter.maxHardWords;
  static const int maxHardChars = TtsClauseSplitter.maxHardChars;

  static List<PlannedTtsSegment> plan({
    required String text,
    FormattedTextResult? formattedResult,
    required TtsLanguageMode languageMode,
    required String uiLanguageCode,
    int paragraphPauseMs = TextFormatterConfig.paragraphPauseMs,
  }) {
    if (text.trim().isEmpty) return const [];

    final paragraphs = _extractParagraphSpans(text, formattedResult);
    if (paragraphs.isEmpty) return const [];

    var fallbackLang = _initialFallbackLanguage(
      text: text,
      languageMode: languageMode,
      uiLanguageCode: uiLanguageCode,
    );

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
        _appendSegmentsForLanguageSpan(langSpan, planned);
      }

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

    if (planned.isNotEmpty && planned.last.pauseAfterMs > 0) {
      planned[planned.length - 1] = planned.last.copyWith(pauseAfterMs: 0);
    }

    return planned;
  }

  static String _initialFallbackLanguage({
    required String text,
    required TtsLanguageMode languageMode,
    required String uiLanguageCode,
  }) {
    final normalizedUiLang = uiLanguageCode.toLowerCase().startsWith('en')
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;

    // Fallback awal memakai bahasa dominan dokumen (bila jelas) agar judul
    // pendek / angka di awal halaman berbahasa Inggris tidak ikut bahasa UI.
    final documentDominantLang = languageMode == TtsLanguageMode.auto
        ? TextLanguageDetector.detect(text).languageCode
        : null;

    return switch (languageMode) {
      TtsLanguageMode.indonesian => TextLanguageDetector.indonesianCode,
      TtsLanguageMode.english => TextLanguageDetector.englishCode,
      TtsLanguageMode.auto => documentDominantLang ?? normalizedUiLang,
    };
  }

  static void _appendSegmentsForLanguageSpan(
    LanguageTextSegment langSpan,
    List<PlannedTtsSegment> planned,
  ) {
    final subSlices = TtsClauseSplitter.splitNaturalClauses(
      langSpan.text,
      baseOffset: langSpan.startOffset,
    );
    for (final slice in subSlices) {
      if (slice.text.trim().isEmpty) continue;
      // Jaring pengaman panjang maksimum Android TTS.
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

  static List<TextSlice> _extractParagraphSpans(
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

    // Mode teks mentah: pecah per blok baris agar tetap menjaga jeda alami.
    final spans = <TextSlice>[];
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
}
