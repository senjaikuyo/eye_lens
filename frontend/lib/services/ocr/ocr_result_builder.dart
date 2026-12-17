import 'dart:typed_data';
import 'dart:ui';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_diagnostic_collector.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';
import 'package:eye_lens/services/ocr/vertical_text_detector.dart';
import 'package:eye_lens/utils/image_dimension_helper.dart';

/// Penyusun [OcrResult], [OcrPassRecord], dan lampiran diagnostik dari keluaran [OcrEngine].
///
/// Alur Scan & OCR:
/// 1. [OcrService] menjalankan pass pengenalan pada [OcrEngine].
/// 2. [OcrResultBuilder] *(di sini)* menyusun blok, mendeteksi kolom vertikal via [VerticalTextDetector], memformat teks lewat [TextFormatter], dan melampirkan [OcrDiagnosticCollector].
/// 3. [OcrRotationSelector] membandingkan hasil kandidat rotasi bila orientasi belum tegak.
class OcrResultBuilder {
  const OcrResultBuilder._();

  /// Membangun [OcrResult] lengkap dari [OcrPage] dan [imageSize] tanpa filter noise.
  static Future<OcrResult> build({
    required OcrPage recognizedText,
    required Size imageSize,
  }) async {
    final allLines = <OcrLineData>[];
    final originalBlockBounds = <Rect>[];

    for (int bIdx = 0; bIdx < recognizedText.blocks.length; bIdx++) {
      final block = recognizedText.blocks[bIdx];
      originalBlockBounds.add(block.boundingBox);
      for (final line in block.lines) {
        if (line.text.trim().isEmpty) continue;
        final words = [
          for (final elem in line.elements)
            if (elem.text.trim().isNotEmpty)
              OcrWordData(
                text: elem.text,
                boundingBox: elem.boundingBox,
                confidence: elem.confidence,
              ),
        ];
        allLines.add(
          OcrLineData(
            text: line.text,
            boundingBox: line.boundingBox,
            confidence: line.confidence,
            angle: line.angle,
            blockIndex: bIdx,
            elements: words,
          ),
        );
      }
    }

    final orientedLines = [
      for (final line in allLines)
        line.withOrientation(TextOrientationAnalyzer.analyzeLine(line)),
    ];

    final filteredBlocks = _buildDocumentBlocks(
      orientedLines: orientedLines,
      originalBlockBounds: originalBlockBounds,
    );
    final documentData = OcrDocumentData(
      blocks: filteredBlocks,
      rawText: orientedLines.map((l) => l.text).join('\n'),
      allRawLines: orientedLines,
    );

    final formattedResult = await TextFormatter.formatWithCompute(documentData);
    final finalText = formattedResult.fullText.isNotEmpty
        ? formattedResult.fullText
        : documentData.blocks
              .expand((b) => b.lines)
              .map((l) => l.text)
              .join('\n');

    final elements = <OcrElement>[];
    int elementIndex = 0;
    for (final block in documentData.blocks) {
      for (final line in block.lines) {
        elements.add(
          OcrElement(
            id: 'elem_${elementIndex++}',
            text: line.text,
            boundingBox: line.boundingBox,
          ),
        );
      }
    }

    return OcrResult(
      fullText: finalText,
      elements: elements,
      imageSize: imageSize,
      documentData: documentData,
      formattedResult: formattedResult,
      rawLinesCount: orientedLines.length,
      rawLines: orientedLines,
    );
  }

  /// Membangun catatan diagnostik untuk satu pass pengenalan OCR.
  static Future<OcrPassRecord> buildPassRecord({
    required String passName,
    required int durationMs,
    required OcrResult result,
    required int rotationDegrees,
    required Uint8List imageBytes,
  }) async {
    return OcrPassRecord(
      name: passName,
      durationMs: durationMs,
      orientation: TextOrientationAnalyzer.analyze(result.rawLines).toJson(),
      rawLines: result.rawLinesCount,
      acceptedLines: result.rawLines.length,
      rejectedLines: 0,
      confidence: ConfidenceStats.fromLines(result.rawLines),
      lineHeights: LineHeightStats.fromLines(result.rawLines),
      angles: result.rawLines.map((l) => l.angle).toList(),
      rotationDegrees: rotationDegrees,
      submittedImageSize: await ImageDimensionHelper.getImageSize(imageBytes),
    );
  }

  /// Menyusun laporan diagnostik (K0) untuk satu foto dan melampirkannya ke [OcrResult].
  static OcrResult attachDiagnostics({
    required OcrDiagnosticCollector diagnostics,
    required OcrResult result,
    required Size imageSize,
    required List<OcrPassRecord> passRecords,
    required Stopwatch totalStopwatch,
  }) {
    if (!diagnostics.isActive) return result;

    final report = diagnostics.finalize(
      imageSentToEngine: imageSize,
      passes: passRecords,
      rejectedLines: const [],
      rawText: result.rawLines.map((l) => l.text).join('\n'),
      filteredText: result.documentData?.rawText ?? '',
      formattedText: result.fullText,
      totalDurationMs: totalStopwatch.elapsedMilliseconds,
    );
    if (report == null) return result;
    return result.copyWith(diagnosticJson: report.toJsonString());
  }

  /// Mengembalikan hasil pass 1 bila tersedia saat proses rotasi opsional timeout.
  static OcrResult resolveTimeoutFallback(OcrResult? pass1) {
    if (pass1 != null && pass1.fullText.trim().isNotEmpty) {
      return pass1;
    }
    return OcrResult.failed(OcrFailureType.timeout);
  }

  static List<OcrBlockData> _buildDocumentBlocks({
    required List<OcrLineData> orientedLines,
    required List<Rect> originalBlockBounds,
  }) {
    final verticalColumns = VerticalTextDetector.characterColumns(
      orientedLines,
    );
    final verticalLines = <OcrLineData>{
      for (final column in verticalColumns) ...column,
    };

    final blockMap = <int, List<OcrLineData>>{};
    for (final line in orientedLines) {
      if (verticalLines.contains(line)) continue;
      blockMap.putIfAbsent(line.blockIndex, () => []).add(line);
    }

    final blocks = <OcrBlockData>[];
    for (final entry in blockMap.entries) {
      final bIdx = entry.key;
      final linesInBlock = entry.value;
      final originalBounds = (bIdx >= 0 && bIdx < originalBlockBounds.length)
          ? originalBlockBounds[bIdx]
          : linesInBlock.first.boundingBox;
      blocks.add(
        OcrBlockData(
          text: linesInBlock.map((l) => l.text).join('\n'),
          boundingBox: originalBounds,
          lines: linesInBlock,
        ),
      );
    }

    for (final column in verticalColumns) {
      final bounds = column
          .map((line) => line.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      blocks.add(
        OcrBlockData(
          text: column.map((line) => line.text).join('\n'),
          boundingBox: bounds,
          lines: column,
        ),
      );
    }
    return blocks;
  }
}
