import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_detector.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_merger.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_segmenter.dart';

/// Hasil segmentasi satu strip vertikal menjadi kotak-kotak karakter tegak
/// dari atas ke bawah dalam koordinat citra sumber.
class StackedVerticalStripSegmentation {
  final Rect stripRect;
  final List<Rect> glyphRects;
  final ui.Color backgroundColor;

  const StackedVerticalStripSegmentation({
    required this.stripRect,
    required this.glyphRects,
    required this.backgroundColor,
  });
}

/// Slot horizontal satu karakter pada kanvas sementara yang dikirim ke OCR.
class HorizontalGlyphSlot {
  final Rect originalRect;
  final double canvasLeft;
  final double canvasRight;

  const HorizontalGlyphSlot({
    required this.originalRect,
    required this.canvasLeft,
    required this.canvasRight,
  });

  double get canvasCenterX => (canvasLeft + canvasRight) / 2;
}

/// Kanvas horizontal sementara hasil penyusunan ulang karakter vertikal tegak.
class HorizontalStripCanvas {
  final Uint8List pngBytes;
  final Size size;
  final List<HorizontalGlyphSlot> slots;
  final double gapX;

  const HorizontalStripCanvas({
    required this.pngBytes,
    required this.size,
    required this.slots,
    required this.gapX,
  });
}

/// Facade untuk menangani teks vertikal bertumpuk (seperti papan `D/O/R/O/N/G`)
/// tanpa memodifikasi plugin native `mobile_ocr`.
///
/// Alur Pemulihan Teks Vertikal Bertumpuk:
/// 1. [OcrService] memanggil [StackedVerticalOcrHelper] *(di sini)* saat pass 1 gagal atau terpecah pada strip vertikal.
/// 2. [StackedVerticalDetector] mencari kandidat strip vertikal.
/// 3. [StackedVerticalSegmenter] memecah strip menjadi kotak huruf, lalu [buildHorizontalCanvas] merangkainya ke kanvas horizontal.
/// 4. [StackedVerticalMerger] memetakan hasil OCR kanvas kembali ke [OcrPage] di posisi vertikal asli.
class StackedVerticalOcrHelper {
  const StackedVerticalOcrHelper._();

  /// Ambang rasio tinggi/lebar yang memicu rotasi 90° di `mobile_ocr/ImageUtils.kt`.
  static const double verticalAspectThreshold = 1.5;

  /// Batas jumlah strip kandidat yang diproses agar waktu inferensi tetap terkendali.
  static const int maxCandidateStrips = 4;

  /// Tinggi target normalisasi tiap huruf pada kanvas horizontal sementara.
  static const double targetGlyphHeight = 64.0;

  /// Jarak horizontal antar huruf pada kanvas sementara (~0.19x tinggi huruf).
  static const double canvasGapX = 12.0;

  /// Padding latar bersih di sekeliling strip agar DBNet tidak memotong tepi huruf.
  static const double canvasPaddingX = 48.0;
  static const double canvasPaddingY = 32.0;

  /// Mengecek apakah seluruh hasil pass 1 merupakan pecahan pendek dari papan vertikal.
  static bool looksLikeFragmentedVerticalColumn(List<OcrLineData> pass1Lines) =>
      StackedVerticalDetector.looksLikeFragmentedVerticalColumn(pass1Lines);

  /// Memilih kandidat strip vertikal dari daftar region detektor dan hasil pass 1.
  static List<Rect> selectCandidateStrips({
    required List<Rect> detectedRegions,
    required List<OcrLineData> pass1Lines,
    required Size imageSize,
  }) => StackedVerticalDetector.selectCandidateStrips(
    detectedRegions: detectedRegions,
    pass1Lines: pass1Lines,
    imageSize: imageSize,
  );

  /// Pencarian fallback di seluruh citra bila pass 1 dan detektor kosong.
  static List<Rect> findWholeImageVerticalStrips({
    required Uint8List rgba,
    required int width,
    required int height,
  }) => StackedVerticalDetector.findWholeImageVerticalStrips(
    rgba: rgba,
    width: width,
    height: height,
  );

  /// Memisahkan satu strip vertikal menjadi daftar kotak huruf tegak (atas -> bawah).
  static StackedVerticalStripSegmentation? segmentVerticalStrip({
    required Uint8List rgba,
    required int imageWidth,
    required int imageHeight,
    required Rect stripRect,
  }) => StackedVerticalSegmenter.segmentVerticalStrip(
    rgba: rgba,
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    stripRect: stripRect,
  );

  /// Menyusun potongan-potongan huruf tegak dari [segmentation] ke dalam satu
  /// kanvas horizontal bersih (PNG) agar PP-OCRv5 membacanya dalam orientasi 0°.
  static Future<HorizontalStripCanvas?> buildHorizontalCanvas({
    required ui.Image sourceImage,
    required StackedVerticalStripSegmentation segmentation,
  }) async {
    final glyphs = segmentation.glyphRects;
    if (glyphs.isEmpty) return null;

    final drawWidths = <double>[];
    for (final rect in glyphs) {
      final scale = targetGlyphHeight / math.max(1.0, rect.height);
      drawWidths.add((rect.width * scale).clamp(14.0, targetGlyphHeight * 1.6));
    }

    final contentWidth =
        drawWidths.fold<double>(0, (sum, w) => sum + w) +
        canvasGapX * math.max(0, glyphs.length - 1);
    final totalWidth = (contentWidth + canvasPaddingX * 2).ceil();
    final totalHeight = (targetGlyphHeight + canvasPaddingY * 2).ceil();
    if (totalWidth <= 0 || totalHeight <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, totalWidth.toDouble(), totalHeight.toDouble()),
      ui.Paint()..color = segmentation.backgroundColor,
    );

    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    final slots = <HorizontalGlyphSlot>[];
    var cursorX = canvasPaddingX;
    for (var i = 0; i < glyphs.length; i++) {
      final src = glyphs[i];
      final dstW = drawWidths[i];
      final dst = Rect.fromLTWH(
        cursorX,
        canvasPaddingY,
        dstW,
        targetGlyphHeight,
      );
      canvas.drawImageRect(sourceImage, src, dst, paint);
      slots.add(
        HorizontalGlyphSlot(
          originalRect: src,
          canvasLeft: dst.left,
          canvasRight: dst.right,
        ),
      );
      cursorX += dstW + canvasGapX;
    }

    ui.Picture? picture;
    ui.Image? rendered;
    try {
      picture = recorder.endRecording();
      rendered = await picture.toImage(totalWidth, totalHeight);
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      return HorizontalStripCanvas(
        pngBytes: data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        ),
        size: Size(totalWidth.toDouble(), totalHeight.toDouble()),
        slots: List.unmodifiable(slots),
        gapX: canvasGapX,
      );
    } finally {
      rendered?.dispose();
      picture?.dispose();
    }
  }

  /// Memetakan hasil pengenalan OCR dari [canvas] horizontal kembali ke daftar [OcrLine].
  static List<OcrLine> mapHorizontalRecognitionToVerticalLines({
    required OcrPage recognizedCanvas,
    required HorizontalStripCanvas canvas,
  }) => StackedVerticalMerger.mapHorizontalRecognitionToVerticalLines(
    recognizedCanvas: recognizedCanvas,
    canvas: canvas,
  );

  /// Memutuskan apakah hasil pemulihan vertikal bertumpuk lebih baik dibanding pass 1.
  static bool shouldAcceptRecovery({
    required List<OcrLine> recoveredLines,
    required List<OcrLineData> existingLinesInStrip,
  }) => StackedVerticalMerger.shouldAcceptRecovery(
    recoveredLines: recoveredLines,
    existingLinesInStrip: existingLinesInStrip,
  );

  /// Menggabungkan hasil pemulihan vertikal ke [basePage].
  static OcrPage mergeIntoPage({
    required OcrPage basePage,
    required List<Rect> replacedStrips,
    required List<OcrLine> recoveredLines,
  }) => StackedVerticalMerger.mergeIntoPage(
    basePage: basePage,
    replacedStrips: replacedStrips,
    recoveredLines: recoveredLines,
  );

  /// Menjalankan alur penuh pemulihan strip vertikal pada [imageBytes] lalu
  /// menggabungkan hasilnya ke [basePage].
  static Future<OcrPage> recoverStripsInImage({
    required OcrPage basePage,
    required List<OcrLineData> pass1Lines,
    required List<Rect> detectedRegions,
    required Uint8List imageBytes,
    required Size recognizedSize,
    required bool Function() isDisposed,
    required Future<OcrPage> Function(Uint8List pngBytes) recognizeCanvasBytes,
  }) async {
    var candidateStrips = selectCandidateStrips(
      detectedRegions: detectedRegions,
      pass1Lines: pass1Lines,
      imageSize: recognizedSize,
    );
    if (candidateStrips.isEmpty && pass1Lines.isNotEmpty) return basePage;

    ui.Image? decoded;
    try {
      decoded = await decodeImageFromList(imageBytes);
      final rgbaData = await decoded.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (rgbaData == null) return basePage;
      final rgba = rgbaData.buffer.asUint8List(
        rgbaData.offsetInBytes,
        rgbaData.lengthInBytes,
      );

      if (candidateStrips.isEmpty && pass1Lines.isEmpty) {
        candidateStrips = findWholeImageVerticalStrips(
          rgba: rgba,
          width: decoded.width,
          height: decoded.height,
        );
      }
      if (candidateStrips.isEmpty) return basePage;

      final replacedStrips = <Rect>[];
      final recoveredLines = <OcrLine>[];
      for (final stripRect in candidateStrips) {
        if (isDisposed()) break;
        final seg = segmentVerticalStrip(
          rgba: rgba,
          imageWidth: decoded.width,
          imageHeight: decoded.height,
          stripRect: stripRect,
        );
        if (seg == null) continue;
        final canvas = await buildHorizontalCanvas(
          sourceImage: decoded,
          segmentation: seg,
        );
        if (canvas == null) continue;
        final recognized = await recognizeCanvasBytes(canvas.pngBytes);
        final mapped = mapHorizontalRecognitionToVerticalLines(
          recognizedCanvas: recognized,
          canvas: canvas,
        );
        final existing = pass1Lines
            .where((l) => seg.stripRect.inflate(4).contains(l.boundingBox.center))
            .toList(growable: false);
        if (shouldAcceptRecovery(
          recoveredLines: mapped,
          existingLinesInStrip: existing,
        )) {
          replacedStrips.add(seg.stripRect);
          recoveredLines.addAll(mapped);
        }
      }
      if (recoveredLines.isEmpty) return basePage;
      return mergeIntoPage(
        basePage: basePage,
        replacedStrips: replacedStrips,
        recoveredLines: recoveredLines,
      );
    } finally {
      decoded?.dispose();
    }
  }
}
