import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/features/ocr/orientation/orientation_aware_reading_order.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation_analyzer.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Konfigurasi dan ambang batas aturan perapian teks OCR.
class TextFormatterConfig {
  /// Ambang faktor vertikal antar baris untuk memicu paragraf baru (0.8x tinggi median).
  static const double verticalGapFactor = 0.8;

  /// Ambang faktor indentasi baris berikutnya untuk memicu paragraf baru (1.0x tinggi median).
  static const double indentFactor = 1.0;

  /// Rasio lebar baris terhadap lebar kolom untuk mendeteksi penutup paragraf (< 70% lebar kolom).
  static const double paragraphEndWidthRatio = 0.7;

  /// Jeda antar paragraf saat pembacaan TTS dalam milidetik.
  static const int paragraphPauseMs = 300;

  /// Regex deteksi penanda item daftar (misal: "1.", "1)", "a.", "a)", "•", "-", "*").
  static final RegExp listPrefixRegex = RegExp(
    r'^(\d+[\.\)]|[a-zA-Z][\.\)]|[\u2022\u2023\u25E6\u2043\u2219\*\-\–\—])\s+',
  );
}

/// Layanan murni untuk merapikan hasil OCR berbasis struktur spasial (bounding box) dan teks.
class TextFormatter {
  /// Memformat dokumen OCR menggunakan isolate worker (compute) agar UI tidak terblokir.
  static Future<FormattedTextResult> formatWithCompute(
    OcrDocumentData data,
  ) async {
    try {
      return await compute(_computeEntry, data);
    } catch (e) {
      debugPrint('[TextFormatter] Isolate error, fallback to synchronous: $e');
      return format(data);
    }
  }

  static FormattedTextResult _computeEntry(OcrDocumentData data) {
    return TextFormatter.format(data);
  }

  /// Fungsi murni utama: memformat dokumen OCR menjadi daftar paragraf dan kata berindeks.
  static FormattedTextResult format(OcrDocumentData data) {
    // Karakter dari mesin OCR tidak dikoreksi memakai kamus.
    if (data.blocks.isEmpty) {
      return formatRawText(data.rawText);
    }

    // 1. Kumpulkan semua baris valid
    final List<OcrLineData> allLines = [];
    for (final block in data.blocks) {
      for (final line in block.lines) {
        if (line.text.trim().isNotEmpty) {
          allLines.add(line);
        }
      }
    }

    if (allLines.isEmpty) {
      return formatRawText(data.rawText);
    }

    // 3. Pertahankan blok sumber sebagai unit baca. Resolver mengurutkan
    // kolom dan blok, tetapi tidak pernah mencampurkan baris lintas blok.
    final orderedBlocks = OrientationAwareReadingOrder.resolve(data.blocks);

    final List<_RawParagraphAccumulator> rawParagraphs = [];

    // 4. Proses blok demi blok; gabungkan run blok satu-baris dari detektor
    // per-baris (mis. PaddleOCR) agar fragmen pada baris horizontal yang sama
    // menyatu (mis. "2 AIR TAHU Rp 24,000") dan jeda paragraf mengikuti celah
    // vertikal di citra asli.
    int index = 0;
    while (index < orderedBlocks.length) {
      final block = orderedBlocks[index];
      if (block.lines.length == 1) {
        final run = <OcrLineData>[];
        while (index < orderedBlocks.length &&
            orderedBlocks[index].lines.length == 1) {
          run.add(orderedBlocks[index].lines.single);
          index++;
        }
        _processSingleLineBlockRun(
          lines: run,
          outputParagraphs: rawParagraphs,
        );
      } else {
        // Paragraph geometry belongs to this block, not a distant title/card.
        final heights =
            block.lines
                .map((l) => l.boundingBox.height)
                .where((h) => h > 0 && h.isFinite)
                .toList()
              ..sort();
        final middle = heights.length ~/ 2;
        final median = heights.isEmpty
            ? 12.0
            : heights.length.isOdd
            ? heights[middle]
            : (heights[middle - 1] + heights[middle]) / 2;
        _processBlockLines(
          block: block,
          safeMedianHeight: max(12.0, median),
          outputParagraphs: rawParagraphs,
        );
        index++;
      }
    }

    if (rawParagraphs.isEmpty) {
      return formatRawText(data.rawText);
    }

    // 6. Bangun hasil akhir terformat dengan pemetaan indeks karakter persis
    return _buildFormattedResult(rawParagraphs);
  }

  /// Memproses baris-baris dalam satu blok dan membaginya ke dalam paragraf logis.
  static void _processBlockLines({
    required OcrBlockData block,
    required double safeMedianHeight,
    required List<_RawParagraphAccumulator> outputParagraphs,
  }) {
    final isVerticalSingleCharColumn =
        block.lines.length >= 2 &&
        block.lines.every((l) => l.text.trim().length == 1);

    _RawParagraphAccumulator? currentPara;
    OcrLineData? prevLine;

    for (final rawLine in block.lines) {
      final lineText = rawLine.text;

      final isCurrentListItem = TextFormatterConfig.listPrefixRegex.hasMatch(
        lineText,
      );

      bool startNewParagraph = false;

      if (currentPara == null || prevLine == null) {
        startNewParagraph = true;
      } else if (isVerticalSingleCharColumn) {
        // Kolom karakter vertikal (mis. D/O/R/O/N/G) dipertahankan satu karakter
        // per baris dengan pemisah newline tunggal tanpa pemecahan paragraf acak.
        startNewParagraph = false;
      } else {
        final prevLineIsListItem = currentPara.isListItem;

        // Aturan 1: Item daftar selalu berdiri sendiri
        if (isCurrentListItem || prevLineIsListItem) {
          startNewParagraph = true;
        } else {
          // Aturan 2: Jarak vertikal antar baris > 0.8x tinggi median
          final verticalGap =
              rawLine.boundingBox.top - prevLine.boundingBox.bottom;
          final isLargeVerticalGap =
              verticalGap >
              (TextFormatterConfig.verticalGapFactor * safeMedianHeight);

          // Aturan 3: Baris berikutnya menjorok ke dalam (indentasi) > 1.0x tinggi baris
          final indentFromPrev =
              rawLine.boundingBox.left - prevLine.boundingBox.left;
          final indentFromBlock =
              rawLine.boundingBox.left - block.boundingBox.left;
          final isIndented =
              indentFromPrev >
                  (TextFormatterConfig.indentFactor * safeMedianHeight) ||
              indentFromBlock >
                  (TextFormatterConfig.indentFactor * safeMedianHeight);

          // Aturan 4: Baris sebelumnya adalah penutup paragraf (lebar < 70% lebar kolom)
          final prevLineWidth = prevLine.boundingBox.width;
          final isPrevLineShort =
              prevLineWidth <
              (max(1.0, block.boundingBox.width) *
                  TextFormatterConfig.paragraphEndWidthRatio);

          if (isLargeVerticalGap || isIndented || isPrevLineShort) {
            startNewParagraph = true;
          }
        }
      }

      if (startNewParagraph) {
        if (currentPara != null && currentPara.hasContent) {
          outputParagraphs.add(currentPara);
        }
        currentPara = _RawParagraphAccumulator(isListItem: isCurrentListItem);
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

  /// Memproses rangkaian blok satu-baris yang sudah berurutan:
  /// 1. Menggabungkan fragmen yang berada pada satu baris visual (kiri->kanan)
  ///    dengan pemisah spasi tunggal (mis. "2" + "AIR TAHU" + "Rp 24,000").
  /// 2. Mengelompokkan baris-baris yang rapat secara vertikal ke dalam satu
  ///    paragraf (`\n`), dan memulai paragraf baru (`\n\n`) saat terdapat celah
  ///    vertikal lebar, perpindahan kolom, perubahan orientasi, atau item daftar.
  static void _processSingleLineBlockRun({
    required List<OcrLineData> lines,
    required List<_RawParagraphAccumulator> outputParagraphs,
  }) {
    if (lines.isEmpty) return;

    final dominantOrientation = TextOrientationAnalyzer.analyze(
      lines,
    ).dominantOrientation;
    final readAxis = readingAxisFor(dominantOrientation);
    final crossAxis = crossAxisFor(readAxis);

    final segments = [
      for (final line in lines)
        _ProjectedSegment.from(
          line: line,
          fallbackOrientation: dominantOrientation,
          readAxis: readAxis,
          crossAxis: crossAxis,
        ),
    ];

    // 1. Gabungkan fragmen sejajar pada baris visual yang sama.
    final rows = <_VisualRow>[];
    for (final segment in segments) {
      if (rows.isNotEmpty && _isSameVisualRow(rows.last.lastSegment, segment)) {
        rows.last.append(segment);
      } else {
        rows.add(_VisualRow(segment));
      }
    }

    // 2. Kelompokkan baris visual ke dalam paragraf berdasarkan jarak vertikal.
    _RawParagraphAccumulator? currentPara;
    _VisualRow? prevRow;

    for (final row in rows) {
      final lineText = row.text;
      final isCurrentListItem = TextFormatterConfig.listPrefixRegex.hasMatch(
        lineText,
      );

      bool startNewParagraph = false;
      if (currentPara == null || prevRow == null) {
        startNewParagraph = true;
      } else if (isCurrentListItem || currentPara.isListItem) {
        startNewParagraph = true;
      } else if (row.orientation != prevRow.orientation) {
        startNewParagraph = true;
      } else {
        final refHeight = max(
          12.0,
          (prevRow.crossHeight + row.crossHeight) / 2.0,
        );
        final crossGap = row.crossMin - prevRow.crossMax;
        final isColumnJumpBack = crossGap < -(refHeight * 0.5);
        final isLargeVerticalGap =
            crossGap > (TextFormatterConfig.verticalGapFactor * refHeight);
        final readOverlap =
            min(prevRow.readMax, row.readMax) -
            max(prevRow.readMin, row.readMin);
        final isHorizontallyDisjoint = readOverlap < -(refHeight * 2.0);

        if (isColumnJumpBack || isLargeVerticalGap || isHorizontallyDisjoint) {
          startNewParagraph = true;
        }
      }

      if (startNewParagraph) {
        if (currentPara != null && currentPara.hasContent) {
          outputParagraphs.add(currentPara);
        }
        currentPara = _RawParagraphAccumulator(isListItem: isCurrentListItem);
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

  /// Menilai apakah dua fragmen berurutan berada pada baris visual yang sama.
  static bool _isSameVisualRow(
    _ProjectedSegment prev,
    _ProjectedSegment curr,
  ) {
    if (prev.orientation != curr.orientation) return false;

    final minCrossHeight = max(1.0, min(prev.crossHeight, curr.crossHeight));
    // Fragmen berikutnya harus berada di kanan/maju sepanjang sumbu baca.
    if (curr.readCenter <= prev.readCenter) return false;
    if (curr.readMin < prev.readMax - minCrossHeight * 0.5) return false;

    final crossOverlap =
        min(prev.crossMax, curr.crossMax) - max(prev.crossMin, curr.crossMin);
    if (crossOverlap >= minCrossHeight * 0.4) {
      return true;
    }

    final centerDelta = (curr.crossCenter - prev.crossCenter).abs();
    return centerDelta <= minCrossHeight * 0.55;
  }

  /// Fallback untuk memformat teks mentah jika tidak ada data posisi/koordinat.
  static FormattedTextResult formatRawText(String rawText) {
    if (rawText.isEmpty) return FormattedTextResult.empty;
    return _buildFormattedResult([
      for (final line in rawText.split('\n'))
        _RawParagraphAccumulator(
          isListItem: TextFormatterConfig.listPrefixRegex.hasMatch(line),
        )..appendLine(line, isFirstLine: true),
    ], paragraphSeparator: '\n');
  }

  /// Membangun FormattedTextResult dengan pemetaan indeks karakter yang persis.
  static FormattedTextResult _buildFormattedResult(
    List<_RawParagraphAccumulator> rawParagraphs, {
    String paragraphSeparator = '\n\n',
  }) {
    final StringBuffer fullTextBuffer = StringBuffer();
    final List<FormattedParagraph> paragraphs = [];
    final List<FormattedWord> allWords = [];

    for (int pIdx = 0; pIdx < rawParagraphs.length; pIdx++) {
      final paraAcc = rawParagraphs[pIdx];
      final paraString = paraAcc.toString();
      if (pIdx > 0) {
        fullTextBuffer.write(paragraphSeparator);
      }

      final int paraStartIndex = fullTextBuffer.length;
      final List<FormattedWord> paraWords = [];

      // Pecah paragraf menjadi kata-kata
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

      final int paraEndIndex = fullTextBuffer.length;
      final formattedParagraph = FormattedParagraph(
        text: paraString,
        startIndex: paraStartIndex,
        endIndex: paraEndIndex,
        index: paragraphs.length,
        words: paraWords,
        isListItem: paraAcc.isListItem,
      );

      paragraphs.add(formattedParagraph);
    }

    return FormattedTextResult(
      fullText: fullTextBuffer.toString(),
      paragraphs: paragraphs,
      allWords: allWords,
    );
  }
}

/// Akumulator pembentuk satu paragraf dari baris-baris berurutan.
class _RawParagraphAccumulator {
  final bool isListItem;
  final StringBuffer _buffer = StringBuffer();

  _RawParagraphAccumulator({required this.isListItem});

  bool get hasContent => _buffer.isNotEmpty;

  void appendLine(String line, {required bool isFirstLine}) {
    if (isFirstLine) {
      _buffer.write(line);
      return;
    }

    // Preserve line boundaries and hyphens instead of guessing word joins.
    _buffer.write('\n');
    _buffer.write(line);
  }

  @override
  String toString() => _buffer.toString();
}

/// Proyeksi koordinat satu baris OCR pada sumbu baca dan sumbu cross dokumen.
class _ProjectedSegment {
  final String text;
  final TextOrientation orientation;
  final double readMin;
  final double readMax;
  final double crossMin;
  final double crossMax;

  const _ProjectedSegment({
    required this.text,
    required this.orientation,
    required this.readMin,
    required this.readMax,
    required this.crossMin,
    required this.crossMax,
  });

  double get readCenter => (readMin + readMax) / 2.0;
  double get crossCenter => (crossMin + crossMax) / 2.0;
  double get crossHeight => max(1.0, crossMax - crossMin);

  factory _ProjectedSegment.from({
    required OcrLineData line,
    required TextOrientation fallbackOrientation,
    required Offset readAxis,
    required Offset crossAxis,
  }) {
    final rect = line.boundingBox;
    final corners = [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ];
    double readMin = double.infinity;
    double readMax = double.negativeInfinity;
    double crossMin = double.infinity;
    double crossMax = double.negativeInfinity;

    for (final corner in corners) {
      final readProj = corner.dx * readAxis.dx + corner.dy * readAxis.dy;
      final crossProj = corner.dx * crossAxis.dx + corner.dy * crossAxis.dy;
      if (readProj < readMin) readMin = readProj;
      if (readProj > readMax) readMax = readProj;
      if (crossProj < crossMin) crossMin = crossProj;
      if (crossProj > crossMax) crossMax = crossProj;
    }

    return _ProjectedSegment(
      text: line.text,
      orientation: line.orientation?.orientation ?? fallbackOrientation,
      readMin: readMin,
      readMax: readMax,
      crossMin: crossMin,
      crossMax: crossMax,
    );
  }
}

/// Baris visual hasil penggabungan satu atau beberapa fragmen horizontal.
class _VisualRow {
  String _text;
  final TextOrientation orientation;
  double readMin;
  double readMax;
  double crossMin;
  double crossMax;
  _ProjectedSegment lastSegment;

  _VisualRow(_ProjectedSegment first)
    : _text = first.text,
      orientation = first.orientation,
      readMin = first.readMin,
      readMax = first.readMax,
      crossMin = first.crossMin,
      crossMax = first.crossMax,
      lastSegment = first;

  String get text => _text;
  double get crossHeight => max(1.0, crossMax - crossMin);

  void append(_ProjectedSegment next) {
    _text = '${_text.trimRight()} ${next.text.trimLeft()}';
    if (next.readMin < readMin) readMin = next.readMin;
    if (next.readMax > readMax) readMax = next.readMax;
    if (next.crossMin < crossMin) crossMin = next.crossMin;
    if (next.crossMax > crossMax) crossMax = next.crossMax;
    lastSegment = next;
  }
}
