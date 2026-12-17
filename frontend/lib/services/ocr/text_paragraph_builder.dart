import 'dart:math';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/ocr/text_line_cleaner.dart';

/// Pembentuk paragraf logis dan pemetaan indeks kata dari baris OCR terurut.
///
/// Alur Perapian Teks OCR:
/// 1. [TextFormatter] mengurutkan blok melalui [OrientationAwareReadingOrder].
/// 2. [TextLineCleaner] menyaring baris dan membentuk [VisualRow].
/// 3. [TextParagraphBuilder] *(di sini)* membagi baris ke paragraf dan membangun [FormattedTextResult] berindeks presisi.
class TextParagraphBuilder {
  const TextParagraphBuilder._();

  /// Memproses baris-baris dalam satu blok dan membaginya ke dalam paragraf logis.
  static void processBlockLines({
    required OcrBlockData block,
    required double safeMedianHeight,
    required List<RawParagraphAccumulator> outputParagraphs,
  }) {
    final isVerticalSingleCharColumn =
        block.lines.length >= 2 &&
        block.lines.every((l) => l.text.trim().length == 1);

    RawParagraphAccumulator? currentPara;
    OcrLineData? prevLine;

    for (final rawLine in block.lines) {
      final lineText = rawLine.text;
      final isCurrentListItem = TextLineCleaner.isListItem(lineText);
      final startNew = _shouldStartNewBlockParagraph(
        block: block,
        rawLine: rawLine,
        prevLine: prevLine,
        currentPara: currentPara,
        isCurrentListItem: isCurrentListItem,
        isVerticalSingleCharColumn: isVerticalSingleCharColumn,
        safeMedianHeight: safeMedianHeight,
      );

      if (startNew) {
        if (currentPara != null && currentPara.hasContent) {
          outputParagraphs.add(currentPara);
        }
        currentPara = RawParagraphAccumulator(isListItem: isCurrentListItem);
        currentPara.appendLine(lineText, isFirstLine: true);
      } else {
        currentPara!.appendLine(lineText, isFirstLine: false);
      }
      prevLine = rawLine;
    }

    if (currentPara != null && currentPara.hasContent) {
      outputParagraphs.add(currentPara);
    }
  }

  static bool _shouldStartNewBlockParagraph({
    required OcrBlockData block,
    required OcrLineData rawLine,
    required OcrLineData? prevLine,
    required RawParagraphAccumulator? currentPara,
    required bool isCurrentListItem,
    required bool isVerticalSingleCharColumn,
    required double safeMedianHeight,
  }) {
    if (currentPara == null || prevLine == null) return true;
    if (isVerticalSingleCharColumn) return false;
    if (isCurrentListItem || currentPara.isListItem) return true;

    final verticalGap = rawLine.boundingBox.top - prevLine.boundingBox.bottom;
    final isLargeVerticalGap =
        verticalGap > (TextFormatterConfig.verticalGapFactor * safeMedianHeight);
    if (isLargeVerticalGap) return true;

    final indentThreshold = TextFormatterConfig.indentFactor * safeMedianHeight;
    final indentFromPrev = rawLine.boundingBox.left - prevLine.boundingBox.left;
    final indentFromBlock = rawLine.boundingBox.left - block.boundingBox.left;
    if (indentFromPrev > indentThreshold || indentFromBlock > indentThreshold) {
      return true;
    }

    final prevLineWidth = prevLine.boundingBox.width;
    final shortThreshold =
        max(1.0, block.boundingBox.width) *
        TextFormatterConfig.paragraphEndWidthRatio;
    return prevLineWidth < shortThreshold;
  }

  /// Memproses rangkaian blok satu-baris yang sudah berurutan menjadi paragraf.
  static void processSingleLineBlockRun({
    required List<OcrLineData> lines,
    required List<RawParagraphAccumulator> outputParagraphs,
  }) {
    if (lines.isEmpty) return;

    final rows = TextLineCleaner.mergeIntoVisualRows(lines);
    RawParagraphAccumulator? currentPara;
    VisualRow? prevRow;

    for (final row in rows) {
      final lineText = row.text;
      final isCurrentListItem = TextLineCleaner.isListItem(lineText);
      final startNew = _shouldStartNewRowParagraph(
        row: row,
        prevRow: prevRow,
        currentPara: currentPara,
        isCurrentListItem: isCurrentListItem,
      );

      if (startNew) {
        if (currentPara != null && currentPara.hasContent) {
          outputParagraphs.add(currentPara);
        }
        currentPara = RawParagraphAccumulator(isListItem: isCurrentListItem);
        currentPara.appendLine(lineText, isFirstLine: true);
      } else {
        currentPara!.appendLine(lineText, isFirstLine: false);
      }
      prevRow = row;
    }

    if (currentPara != null && currentPara.hasContent) {
      outputParagraphs.add(currentPara);
    }
  }

  static bool _shouldStartNewRowParagraph({
    required VisualRow row,
    required VisualRow? prevRow,
    required RawParagraphAccumulator? currentPara,
    required bool isCurrentListItem,
  }) {
    if (currentPara == null || prevRow == null) return true;
    if (isCurrentListItem || currentPara.isListItem) return true;
    if (row.orientation != prevRow.orientation) return true;

    final refHeight = max(12.0, (prevRow.crossHeight + row.crossHeight) / 2.0);
    final crossGap = row.crossMin - prevRow.crossMax;
    if (crossGap < -(refHeight * 0.5)) return true;
    if (crossGap > TextFormatterConfig.verticalGapFactor * refHeight) {
      return true;
    }

    final readOverlap =
        min(prevRow.readMax, row.readMax) - max(prevRow.readMin, row.readMin);
    return readOverlap < -(refHeight * 2.0);
  }

  /// Membangun [FormattedTextResult] dengan pemetaan indeks karakter yang persis.
  static FormattedTextResult buildFormattedResult(
    List<RawParagraphAccumulator> rawParagraphs, {
    String paragraphSeparator = '\n\n',
  }) {
    final fullTextBuffer = StringBuffer();
    final paragraphs = <FormattedParagraph>[];
    final allWords = <FormattedWord>[];

    for (int pIdx = 0; pIdx < rawParagraphs.length; pIdx++) {
      final paraAcc = rawParagraphs[pIdx];
      final paraString = paraAcc.toString();
      if (pIdx > 0) {
        fullTextBuffer.write(paragraphSeparator);
      }

      final paraStartIndex = fullTextBuffer.length;
      final paraWords = <FormattedWord>[];

      fullTextBuffer.write(paraString);
      for (final match in RegExp(r'\S+').allMatches(paraString)) {
        final word = FormattedWord(
          text: match.group(0)!,
          startIndex: paraStartIndex + match.start,
          endIndex: paraStartIndex + match.end,
          paragraphIndex: paragraphs.length,
          wordIndexInParagraph: paraWords.length,
        );
        paraWords.add(word);
        allWords.add(word);
      }

      paragraphs.add(
        FormattedParagraph(
          text: paraString,
          startIndex: paraStartIndex,
          endIndex: fullTextBuffer.length,
          index: paragraphs.length,
          words: paraWords,
          isListItem: paraAcc.isListItem,
        ),
      );
    }

    return FormattedTextResult(
      fullText: fullTextBuffer.toString(),
      paragraphs: paragraphs,
      allWords: allWords,
    );
  }
}

/// Akumulator pembentuk satu paragraf dari baris-baris berurutan.
class RawParagraphAccumulator {
  final bool isListItem;
  final StringBuffer _buffer = StringBuffer();

  RawParagraphAccumulator({required this.isListItem});

  bool get hasContent => _buffer.isNotEmpty;

  void appendLine(String line, {required bool isFirstLine}) {
    if (isFirstLine) {
      _buffer.write(line);
      return;
    }
    _buffer.write('\n');
    _buffer.write(line);
  }

  @override
  String toString() => _buffer.toString();
}
