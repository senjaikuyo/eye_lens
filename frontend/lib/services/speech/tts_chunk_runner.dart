import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_service.dart';
import 'package:eye_lens/services/speech/tts_text_chunker.dart';
import 'package:eye_lens/services/speech/tts_voice_manager.dart';

/// Satu potongan teks siap ucap dengan offset karakter terhadap induknya.
class TtsSpeechChunk {
  final String text;
  final int offsetInParent;
  final String languageCode;

  const TtsSpeechChunk({
    required this.text,
    required this.offsetInParent,
    required this.languageCode,
  });
}

/// Penyusun dan pelacak antrean chunk teks untuk streaming [TtsService].
///
/// Alur Baca Suara (TTS):
/// 1. [TtsService] menyerahkan teks paragraf atau teks mentah ke [TtsChunkRunner].
/// 2. [TtsChunkRunner] membagi teks per segmen bahasa via [TextLanguageDetector]
///    dan memotongnya sesuai batas panjang [TtsTextChunker].
/// 3. Setiap chunk menyimpan offset karakter eksak untuk sinkronisasi progres kata.
class TtsChunkRunner {
  List<TtsSpeechChunk> rawChunks = const [];
  int rawChunkIndex = 0;

  List<TtsSpeechChunk> paragraphChunks = const [];
  int paragraphChunkIndex = 0;

  // Guard 1x fallback saat engine melempar error di mode offline.
  bool hasFallbackRetriedCurrentChunk = false;
  String? lastAttemptedChunkText;
  String? lastAttemptedChunkLanguage;

  void resetAll() {
    rawChunks = const [];
    rawChunkIndex = 0;
    paragraphChunks = const [];
    paragraphChunkIndex = 0;
    hasFallbackRetriedCurrentChunk = false;
    lastAttemptedChunkText = null;
    lastAttemptedChunkLanguage = null;
  }

  void clearRawChunks() {
    rawChunks = const [];
    rawChunkIndex = 0;
  }

  void clearParagraphChunks() {
    paragraphChunks = const [];
    paragraphChunkIndex = 0;
  }

  int currentParagraphChunkOffset(int fallbackOffset) {
    return paragraphChunkIndex < paragraphChunks.length
        ? paragraphChunks[paragraphChunkIndex].offsetInParent
        : fallbackOffset;
  }

  int currentRawChunkOffset(int fallbackOffset) {
    return rawChunkIndex < rawChunks.length
        ? rawChunks[rawChunkIndex].offsetInParent
        : fallbackOffset;
  }

  ({int index, int offset}) findParagraphAt(
    int charIndex,
    FormattedTextResult result,
  ) {
    for (var i = 0; i < result.paragraphs.length; i++) {
      final p = result.paragraphs[i];
      if (charIndex >= p.startIndex && charIndex <= p.endIndex) {
        return (index: i, offset: charIndex - p.startIndex);
      }
    }
    return (index: 0, offset: 0);
  }

  List<TtsSpeechChunk> buildChunksForText(
    String text, {
    required int baseOffset,
    required String fallbackLanguage,
    required TtsVoiceManager voiceManager,
  }) {
    if (text.trim().isEmpty) return const [];

    if (voiceManager.languageMode != TtsLanguageMode.auto) {
      return _splitIntoChunks(
        text,
        baseOffset: baseOffset,
        languageCode: voiceManager.preferredFallbackLanguage(),
      );
    }

    final segments = TextLanguageDetector.splitIntoLanguageSegments(
      text,
      fallbackLanguageCode: fallbackLanguage,
    );
    final chunks = <TtsSpeechChunk>[];
    for (final segment in segments) {
      if (segment.text.trim().isEmpty) continue;
      chunks.addAll(
        _splitIntoChunks(
          segment.text,
          baseOffset: baseOffset + segment.startOffset,
          languageCode: segment.languageCode,
        ),
      );
      voiceManager.lastDetectedLanguage = segment.languageCode;
    }
    return chunks;
  }

  /// Memecah teks mentah (jalur riwayat / tanpa OCR) per baris/paragraf dan
  /// menggabungkan baris berurutan yang berbahasa sama agar tidak patah-patah.
  List<TtsSpeechChunk> buildChunksForRawText(
    String text, {
    required int baseOffset,
    required TtsVoiceManager voiceManager,
  }) {
    if (text.trim().isEmpty) return const [];

    if (voiceManager.languageMode != TtsLanguageMode.auto) {
      return buildChunksForText(
        text,
        baseOffset: baseOffset,
        fallbackLanguage: voiceManager.preferredFallbackLanguage(),
        voiceManager: voiceManager,
      );
    }

    final mergedRuns = <({String text, int startOffset, String languageCode})>[];
    var start = 0;
    while (start < text.length) {
      final newlineIdx = text.indexOf('\n', start);
      final end = newlineIdx == -1 ? text.length : newlineIdx + 1;
      final line = text.substring(start, end);

      if (line.trim().isEmpty) {
        _appendTrailingBlankLine(mergedRuns, line);
        start = end;
        continue;
      }

      final segments = TextLanguageDetector.splitIntoLanguageSegments(
        line,
        fallbackLanguageCode: voiceManager.lastDetectedLanguage,
      );
      for (final segment in segments) {
        final segStart = baseOffset + start + segment.startOffset;
        _appendOrMergeRun(mergedRuns, segment.text, segStart, segment.languageCode);
        voiceManager.lastDetectedLanguage = segment.languageCode;
      }
      start = end;
    }

    final chunks = <TtsSpeechChunk>[];
    for (final run in mergedRuns) {
      if (run.text.trim().isEmpty) continue;
      chunks.addAll(
        _splitIntoChunks(
          run.text,
          baseOffset: run.startOffset,
          languageCode: run.languageCode,
        ),
      );
    }
    return chunks;
  }

  void _appendTrailingBlankLine(
    List<({String text, int startOffset, String languageCode})> mergedRuns,
    String line,
  ) {
    if (mergedRuns.isEmpty) return;
    final prev = mergedRuns.removeLast();
    mergedRuns.add((
      text: prev.text + line,
      startOffset: prev.startOffset,
      languageCode: prev.languageCode,
    ));
  }

  void _appendOrMergeRun(
    List<({String text, int startOffset, String languageCode})> mergedRuns,
    String text,
    int startOffset,
    String languageCode,
  ) {
    if (mergedRuns.isNotEmpty &&
        mergedRuns.last.languageCode == languageCode &&
        mergedRuns.last.startOffset + mergedRuns.last.text.length == startOffset) {
      final prev = mergedRuns.removeLast();
      mergedRuns.add((
        text: prev.text + text,
        startOffset: prev.startOffset,
        languageCode: prev.languageCode,
      ));
      return;
    }
    mergedRuns.add((
      text: text,
      startOffset: startOffset,
      languageCode: languageCode,
    ));
  }

  List<TtsSpeechChunk> _splitIntoChunks(
    String text, {
    required int baseOffset,
    required String languageCode,
  }) {
    final parts = TtsTextChunker.split(text);
    final chunks = <TtsSpeechChunk>[];
    var runningOffset = baseOffset;
    for (final part in parts) {
      chunks.add(
        TtsSpeechChunk(
          text: part,
          offsetInParent: runningOffset,
          languageCode: languageCode,
        ),
      );
      runningOffset += part.length;
    }
    return chunks;
  }
}
