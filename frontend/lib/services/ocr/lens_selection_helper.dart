import 'dart:math';

import 'package:flutter/material.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/lens_selection_geometry.dart';
import 'package:eye_lens/services/ocr/ocr_text_validator.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/ocr/vertical_text_detector.dart';

export 'package:eye_lens/services/ocr/lens_selection_geometry.dart'
    show LensHandlePosition;

/// Hasil evaluasi pemilihan teks dalam bingkai potongan gambar.
@immutable
class LensSelectionResult {
  final String text;
  final FormattedTextResult? formattedResult;
  final List<OcrLineData> acceptedLines;
  final Rect imageCropRect;
  final OcrTextValidationResult validation;
  final bool hasText;

  const LensSelectionResult({
    required this.text,
    this.formattedResult,
    required this.acceptedLines,
    required this.imageCropRect,
    required this.validation,
    required this.hasText,
  });

  static const LensSelectionResult empty = LensSelectionResult(
    text: '',
    formattedResult: null,
    acceptedLines: [],
    imageCropRect: Rect.zero,
    validation: OcrTextValidationResult(
      hasText: false,
      reason: NoTextReason.rawOcrEmpty,
      alphanumericCount: 0,
      text: '',
    ),
    hasText: false,
  );
}

/// Layanan murni untuk mengelola matematika koordinat, seleksi kata,
/// dan pembacaan teks dalam bingkai Google Lens.
///
/// Alur Seleksi Google Lens:
/// 1. [TextClusterHelper] mendeteksi kelompok teks awal dan evaluasi ketukan.
/// 2. [LensSelectionGeometry] mengonversi bingkai antara ruang layar dan citra.
/// 3. [LensSelectionHelper] *(di sini)* memilih kata di dalam bingkai, memformat via [TextFormatter], dan memvalidasi lewat [OcrTextValidator].
class LensSelectionHelper {
  /// Ukuran minimum bingkai agar tidak mengecil sampai tidak terlihat.
  static const double minFrameSize = 64.0;

  /// Area sentuh minimum untuk aksesibilitas titik pegangan (48dp).
  static const double minTouchTarget = 48.0;

  /// Konstanta geometri bingkai Google Lens resmi.
  static const double lensCornerLength = 28.0;
  static const double lensCornerRadius = 24.0;
  static const double lensStrokeWidth = 3.0;

  /// Menerapkan satu langkah cubit dua jari ke matriks zoom/pan preview,
  /// skala dibatasi 1-6x dan tepi gambar tidak masuk viewport.
  static Matrix4 applyPinchTransform({
    required Matrix4 currentMatrix,
    required Offset previousFocalPoint,
    required Offset focalPoint,
    required double scaleRatio,
    required Size viewportSize,
  }) => LensSelectionGeometry.applyPinchTransform(
    currentMatrix: currentMatrix,
    previousFocalPoint: previousFocalPoint,
    focalPoint: focalPoint,
    scaleRatio: scaleRatio,
    viewportSize: viewportSize,
  );

  /// Menggeser posisi bingkai citra mengikuti gerakan jari di layar tanpa mengubah ukuran.
  static Rect dragImageFrame({
    required Rect currentImageRect,
    required Offset deltaScreen,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) => LensSelectionGeometry.dragImageFrame(
    currentImageRect: currentImageRect,
    deltaScreen: deltaScreen,
    transformMatrix: transformMatrix,
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
  );

  /// Mengonversi persegi bingkai dari koordinat piksel citra asli ke koordinat layar.
  static Rect imageToScreenCoordinates({
    required Rect imageRect,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) => LensSelectionGeometry.imageToScreenCoordinates(
    imageRect: imageRect,
    transformMatrix: transformMatrix,
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
  );

  /// Mengonversi satu titik sentuh dari koordinat layar ke koordinat piksel citra asli.
  static Offset screenToImagePoint({
    required Offset screenPoint,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) => LensSelectionGeometry.screenToImagePoint(
    screenPoint: screenPoint,
    transformMatrix: transformMatrix,
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
  );

  /// Menyesuaikan ukuran bingkai dalam koordinat citra asli saat menyeret handle.
  static Rect resizeImageFrame({
    required Rect currentImageRect,
    required LensHandlePosition handle,
    required Offset deltaScreen,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
    double minFrameSizeDp = minFrameSize,
  }) => LensSelectionGeometry.resizeImageFrame(
    currentImageRect: currentImageRect,
    handle: handle,
    deltaScreen: deltaScreen,
    transformMatrix: transformMatrix,
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
    minFrameSizeDp: minFrameSizeDp,
  );

  /// Menghitung target sentuh pegangan (minimal 48dp) agar tidak terpotong tepi layar.
  static Rect computeHandleTouchRect({
    required LensHandlePosition position,
    required Rect screenFrameRect,
    required Size viewportSize,
    double touchSize = minTouchTarget,
  }) => LensSelectionGeometry.computeHandleTouchRect(
    position: position,
    screenFrameRect: screenFrameRect,
    viewportSize: viewportSize,
    touchSize: touchSize,
  );

  /// Mengonversi persegi bingkai dari koordinat layar ke koordinat piksel citra asli.
  static Rect screenToImageCoordinates({
    required Rect screenRect,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) => LensSelectionGeometry.screenToImageCoordinates(
    screenRect: screenRect,
    transformMatrix: transformMatrix,
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
  );

  /// Menghitung persegi tampilan citra di viewport pada skala 1x (BoxFit.contain).
  static Rect getRenderedImageRect({
    required Size viewportSize,
    required Size originalImageSize,
  }) => LensSelectionGeometry.getRenderedImageRect(
    viewportSize: viewportSize,
    originalImageSize: originalImageSize,
  );

  /// Memilih kata ([OcrWordData]) yang titik tengahnya berada di dalam bingkai potongan.
  /// Jika data kata tidak tersedia, digunakan titik tengah baris ([OcrLineData]).
  static LensSelectionResult selectTextInCrop({
    required List<OcrLineData> rawLines,
    required Rect imageCropRect,
    required Size originalImageSize,
  }) {
    if (rawLines.isEmpty ||
        imageCropRect.width <= 0 ||
        imageCropRect.height <= 0) {
      return LensSelectionResult.empty;
    }

    final selectedLines = _collectSelectedLines(rawLines, imageCropRect);
    if (selectedLines.isEmpty) {
      final validation = OcrTextValidator.evaluate(
        rawOcrText: '',
        filteredText: '',
      );
      return LensSelectionResult(
        text: '',
        formattedResult: null,
        acceptedLines: const [],
        imageCropRect: imageCropRect,
        validation: validation,
        hasText: false,
      );
    }

    final blocks = _groupSelectedLinesIntoBlocks(selectedLines);
    final rawText = selectedLines.map((l) => l.text).join('\n');
    final docData = OcrDocumentData(
      blocks: blocks,
      rawText: rawText,
      allRawLines: selectedLines,
    );

    final formatted = TextFormatter.format(docData);
    final finalText = formatted.fullText.isNotEmpty
        ? formatted.fullText
        : rawText;
    final validation = OcrTextValidator.evaluate(
      rawOcrText: rawText,
      filteredText: finalText,
    );

    return LensSelectionResult(
      text: finalText,
      formattedResult: formatted,
      acceptedLines: selectedLines,
      imageCropRect: imageCropRect,
      validation: validation,
      hasText: validation.hasText,
    );
  }

  static List<OcrLineData> _collectSelectedLines(
    List<OcrLineData> rawLines,
    Rect imageCropRect,
  ) {
    final selectedLines = <OcrLineData>[];
    for (final line in rawLines) {
      if (line.elements.isEmpty) {
        if (imageCropRect.contains(line.boundingBox.center)) {
          selectedLines.add(line);
        }
        continue;
      }

      final selectedWords = line.elements
          .where((w) => imageCropRect.contains(w.boundingBox.center))
          .toList();
      if (selectedWords.isEmpty) continue;

      final newBox = _unionWordBounds(selectedWords);
      final newText = selectedWords.length == line.elements.length
          ? line.text
          : selectedWords.map((w) => w.text).join(' ');

      selectedLines.add(
        OcrLineData(
          text: newText,
          boundingBox: newBox,
          confidence: line.confidence,
          angle: line.angle,
          orientation: line.orientation,
          blockIndex: line.blockIndex,
          elements: selectedWords,
        ),
      );
    }
    return selectedLines;
  }

  static Rect _unionWordBounds(List<OcrWordData> words) {
    double minL = words.first.boundingBox.left;
    double minT = words.first.boundingBox.top;
    double maxR = words.first.boundingBox.right;
    double maxB = words.first.boundingBox.bottom;
    for (final w in words.skip(1)) {
      minL = min(minL, w.boundingBox.left);
      minT = min(minT, w.boundingBox.top);
      maxR = max(maxR, w.boundingBox.right);
      maxB = max(maxB, w.boundingBox.bottom);
    }
    return Rect.fromLTRB(minL, minT, maxR, maxB);
  }

  static List<OcrBlockData> _groupSelectedLinesIntoBlocks(
    List<OcrLineData> selectedLines,
  ) {
    final verticalColumns = VerticalTextDetector.characterColumns(
      selectedLines,
    );
    final verticalLines = <OcrLineData>{
      for (final column in verticalColumns) ...column,
    };

    final blockMap = <int, List<OcrLineData>>{};
    for (final line in selectedLines) {
      if (verticalLines.contains(line)) continue;
      blockMap.putIfAbsent(line.blockIndex, () => []).add(line);
    }

    final blocks = <OcrBlockData>[];
    for (final lines in blockMap.values) {
      final blockRect = lines
          .map((l) => l.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      blocks.add(
        OcrBlockData(
          text: lines.map((l) => l.text).join('\n'),
          boundingBox: blockRect,
          lines: lines,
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
