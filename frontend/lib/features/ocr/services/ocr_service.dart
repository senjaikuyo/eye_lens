import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:path_provider/path_provider.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/engines/paddle_ocr_engine.dart';
import 'package:eye_lens/features/ocr/engines/word_box_splitter.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';
import 'package:eye_lens/core/utils/image_dimension_helper.dart';
import 'package:eye_lens/features/ocr/services/ocr_diagnostic_collector.dart';
import 'package:eye_lens/features/camera/logic/image_blur_detector.dart';
import 'package:eye_lens/features/ocr/preprocessing/ocr_preprocessor.dart';
import 'package:eye_lens/features/ocr/reading_order/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/features/ocr/reading_order/vertical_text_detector.dart';
import 'package:eye_lens/features/ocr/orientation/image_orientation_analyzer.dart';
import 'package:eye_lens/features/ocr/orientation/orientation_transform.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation_analyzer.dart';
import 'package:eye_lens/features/speech/logic/text_formatter.dart';

/// Service untuk ekstraksi karakter teks on-device.
/// - Memakai kontrak [OcrEngine]; mesin bawaan adalah PaddleOCR PP-OCRv5.
/// - Mendukung ekstraksi teks penuh maupun koordinat bounding box setiap elemen/baris.
/// - Merapikan hasil teks otomatis sesuai paragraf asli dan multi-kolom via TextFormatter.
/// - Menjaga privasi: memproses citra via ephemeral temp file yang langsung
///   dimusnahkan di blok `finally` (0 byte penulisan permanen di gawai).
class OcrService {
  static const Duration _passTimeout = Duration(seconds: 45);
  static const Duration _totalTimeout = Duration(seconds: 90);
  final OcrEngine _engine;
  bool _isDisposed = false;

  OcrService({OcrEngine? engine}) : _engine = engine ?? defaultEngine();

  /// Mesin OCR yang dipakai bila pemanggil tidak menentukan sendiri.
  ///
  /// Bawaannya PaddleOCR PP-OCRv5. Mesin lain dapat dipasang lewat konstruktor
  /// untuk pengujian atau bila kelak ada kebutuhan lain.
  static OcrEngine defaultEngine() => PaddleOcrEngine();

  /// Menyiapkan model PP-OCRv5 di background agar scan pertama langsung cepat
  /// tanpa cold-start delay saat pengguna menekan tombol foto.
  Future<void> prewarm() async {
    if (_isDisposed) return;
    final engine = _engine;
    if (engine is PaddleOcrEngine) {
      try {
        await engine.ensureModels();
      } catch (e) {
        debugPrint('[OcrService] Model prewarm failed: ${e.runtimeType}');
      }
    }
  }

  /// Helper untuk membangun OcrResult lengkap dari [OcrPage] dan imageSize.
  /// Semua baris nonkosong diteruskan tanpa filter noise atau karantina.
  @visibleForTesting
  static Future<OcrResult> buildOcrResult({
    required OcrPage recognizedText,
    required Size imageSize,
  }) async {
    final List<OcrLineData> allLines = [];
    final List<Rect> originalBlockBounds = [];

    for (int bIdx = 0; bIdx < recognizedText.blocks.length; bIdx++) {
      final block = recognizedText.blocks[bIdx];
      originalBlockBounds.add(block.boundingBox);
      for (final line in block.lines) {
        if (line.text.trim().isNotEmpty) {
          final List<OcrWordData> words = [];
          for (final elem in line.elements) {
            if (elem.text.trim().isNotEmpty) {
              words.add(
                OcrWordData(
                  text: elem.text,
                  boundingBox: elem.boundingBox,
                  confidence: elem.confidence,
                ),
              );
            }
          }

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
    }

    // Orientasi diestimasi sekali per baris memakai sudut baris + geometri.
    // Estimasi ini ikut ke resolver urutan baca dan ke diagnostik.
    final orientedLines = [
      for (final line in allLines)
        line.withOrientation(TextOrientationAnalyzer.analyzeLine(line)),
    ];

    // Karakter dalam satu kolom vertikal menjadi blok tersendiri. Teksnya
    // tidak pernah dirangkai, sehingga formatter dan TTS tetap menerimanya
    // sebagai karakter individual dari atas ke bawah.
    final verticalColumns = VerticalTextDetector.characterColumns(orientedLines);
    final verticalLines = <OcrLineData>{
      for (final column in verticalColumns) ...column,
    };

    // 2b. Kelompokkan baris horizontal kembali ke blok sumbernya.
    final Map<int, List<OcrLineData>> blockMap = {};
    for (final line in orientedLines) {
      if (verticalLines.contains(line)) continue;
      blockMap.putIfAbsent(line.blockIndex, () => []).add(line);
    }

    final List<OcrBlockData> filteredBlocks = [];
    for (final entry in blockMap.entries) {
      final bIdx = entry.key;
      final linesInBlock = entry.value;
      final originalBounds = (bIdx >= 0 && bIdx < originalBlockBounds.length)
          ? originalBlockBounds[bIdx]
          : linesInBlock.first.boundingBox;
      // Rebuild block text from the retained lines.
      final originalText = linesInBlock.map((l) => l.text).join('\n');

      filteredBlocks.add(
        OcrBlockData(
          text: originalText,
          boundingBox: originalBounds,
          lines: linesInBlock,
        ),
      );
    }

    for (final column in verticalColumns) {
      final bounds = column
          .map((line) => line.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      filteredBlocks.add(
        OcrBlockData(
          text: column.map((line) => line.text).join('\n'),
          boundingBox: bounds,
          lines: column,
        ),
      );
    }

    final documentData = OcrDocumentData(
      blocks: filteredBlocks,
      rawText: orientedLines.map((l) => l.text).join('\n'),
      allRawLines: orientedLines,
    );

    // 3. Rapikan hasil teks menggunakan TextFormatter murni di isolate
    final FormattedTextResult formattedResult =
        await TextFormatter.formatWithCompute(documentData);

    final String finalText = formattedResult.fullText.isNotEmpty
        ? formattedResult.fullText
        : documentData.blocks
              .expand((b) => b.lines)
              .map((l) => l.text)
              .join('\n');

    // 4. Pertahankan karakter sumber pada setiap elemen.
    final List<OcrElement> elements = [];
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

  /// Membersihkan sisa file cache sementara ocr_ephemeral_* saat aplikasi baru dimulai.
  static Future<void> purgeOrphanedCache() async {
    try {
      Directory tempDir;
      try {
        tempDir = await getTemporaryDirectory();
      } catch (_) {
        tempDir = Directory.systemTemp;
      }
      if (!await tempDir.exists()) return;
      final entities = tempDir.listSync();
      for (final entity in entities) {
        if (entity is File && entity.path.contains('ocr_ephemeral_')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('[OcrService] Gagal membersihkan cache yatim: $e');
    }
  }

  /// Menjalankan satu putaran (pass) pengenalan teks pada file sementara di disk.
  ///
  /// [imageBytes] sudah diperkecil di pemanggil. [recognizedSize] adalah ukuran
  /// citra yang benar-benar dibaca mesin, dipakai untuk mengembalikan koordinat
  /// ke ruang citra asli.
  Future<OcrResult> _recognizeSinglePass({
    required Uint8List imageBytes,
    required Size imageSize,
    required Size recognizedSize,
    required Directory tempDir,
    String? passName,
    List<OcrPassRecord>? passRecords,
    Stopwatch? passStopwatch,
    int rotationDegrees = 0,
    bool enableStackedVerticalRecovery = false,
  }) async {
    File? tempFile;
    final localStopwatch = passStopwatch ?? Stopwatch();
    if (!localStopwatch.isRunning) localStopwatch.start();
    try {
      final tempPath =
          '${tempDir.path}/ocr_ephemeral_${DateTime.now().microsecondsSinceEpoch}.jpg';
      tempFile = File(tempPath);
      await tempFile.writeAsBytes(imageBytes);

      var page = fillMissingWordBoxes(
        await _engine.recognize(tempPath).timeout(_passTimeout),
      );

      var raw = await buildOcrResult(
        recognizedText: page,
        imageSize: recognizedSize,
      );

      if (enableStackedVerticalRecovery &&
          _shouldAttemptStackedVerticalRecovery(raw.rawLines)) {
        final recoveredPage = await _recoverStackedVerticalStrips(
          basePage: page,
          pass1Lines: raw.rawLines,
          imageBytes: imageBytes,
          recognizedSize: recognizedSize,
          sourceTempPath: tempPath,
          tempDir: tempDir,
        );
        if (!identical(recoveredPage, page)) {
          page = fillMissingWordBoxes(recoveredPage);
          raw = await buildOcrResult(
            recognizedText: page,
            imageSize: recognizedSize,
          );
        }
      }

      final result = OrientationTransform.scaleResultToOriginal(
        raw,
        imageSize,
        recognizedSize,
      );

      if (passRecords != null) {
        localStopwatch.stop();
        passRecords.add(
          OcrPassRecord(
            name: passName ?? 'pass',
            durationMs: localStopwatch.elapsedMilliseconds,
            orientation: TextOrientationAnalyzer.analyze(result.rawLines)
                .toJson(),
            rawLines: result.rawLinesCount,
            acceptedLines: result.rawLines.length,
            rejectedLines: 0,
            confidence: ConfidenceStats.fromLines(result.rawLines),
            lineHeights: LineHeightStats.fromLines(result.rawLines),
            angles: result.rawLines.map((l) => l.angle).toList(),
            rotationDegrees: rotationDegrees,
            submittedImageSize: await ImageDimensionHelper.getImageSize(
              imageBytes,
            ),
          ),
        );
      }

      return result;
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Menentukan apakah perlu mengecek strip teks vertikal bertumpuk (seperti
  /// papan `D/O/R/O/N/G`) yang gagal dikenali pada pass standar.
  ///
  /// Pada dokumen/stiker horizontal normal dengan banyak baris ber-confidence
  /// sehat, fungsi ini mengembalikan `false` sehingga tidak ada biaya ekstra.
  static bool _shouldAttemptStackedVerticalRecovery(List<OcrLineData> lines) {
    if (lines.isEmpty || lines.length <= 3) return true;
    if (StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(lines)) {
      return true;
    }
    final avgConf = _averageLineConfidence(lines);
    if (avgConf != null && avgConf < 0.75) return true;
    return lines.any((line) {
      final box = line.boundingBox;
      if (box.width <= 0) return false;
      final isTall =
          box.height / box.width >=
          StackedVerticalOcrHelper.verticalAspectThreshold;
      final isWeak = line.confidence == null || line.confidence! < 0.78;
      return isTall && isWeak;
    });
  }

  /// Memulihkan teks vertikal bertumpuk (`D/O/R/O/N/G`) yang gagal dibaca di
  /// pass 1 karena plugin memutar kotak vertikal tinggi 90°.
  Future<OcrPage> _recoverStackedVerticalStrips({
    required OcrPage basePage,
    required List<OcrLineData> pass1Lines,
    required Uint8List imageBytes,
    required Size recognizedSize,
    required String sourceTempPath,
    required Directory tempDir,
  }) async {
    List<Rect> detectedRegions = const [];
    final engine = _engine;
    if (engine is TextRegionOcrEngine) {
      final TextRegionOcrEngine regionEngine = engine as TextRegionOcrEngine;
      try {
        detectedRegions = await regionEngine
            .detectRegions(sourceTempPath)
            .timeout(_passTimeout);
      } catch (e) {
        debugPrint(
          '[OcrService] Deteksi region vertikal dilewati: ${e.runtimeType}',
        );
      }
    }

    var candidateStrips = StackedVerticalOcrHelper.selectCandidateStrips(
      detectedRegions: detectedRegions,
      pass1Lines: pass1Lines,
      imageSize: recognizedSize,
    );

    if (candidateStrips.isEmpty && pass1Lines.isNotEmpty) {
      return basePage;
    }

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

      // Fallback seluruh citra hanya jika pass 1 benar-benar kosong dan detektor
      // belum mengembalikan kotak vertikal tinggi.
      if (candidateStrips.isEmpty && pass1Lines.isEmpty) {
        candidateStrips = StackedVerticalOcrHelper.findWholeImageVerticalStrips(
          rgba: rgba,
          width: decoded.width,
          height: decoded.height,
        );
      }
      if (candidateStrips.isEmpty) return basePage;

      final replacedStrips = <Rect>[];
      final recoveredLines = <OcrLine>[];

      for (final stripRect in candidateStrips) {
        if (_isDisposed) break;
        final segmentation = StackedVerticalOcrHelper.segmentVerticalStrip(
          rgba: rgba,
          imageWidth: decoded.width,
          imageHeight: decoded.height,
          stripRect: stripRect,
        );
        if (segmentation == null) continue;

        final canvas = await StackedVerticalOcrHelper.buildHorizontalCanvas(
          sourceImage: decoded,
          segmentation: segmentation,
        );
        if (canvas == null) continue;

        final recognizedCanvas = await _recognizeEphemeralBytes(
          canvas.pngBytes,
          tempDir: tempDir,
        );
        final mappedLines =
            StackedVerticalOcrHelper.mapHorizontalRecognitionToVerticalLines(
              recognizedCanvas: recognizedCanvas,
              canvas: canvas,
            );

        final existingInStrip = pass1Lines
            .where(
              (line) =>
                  segmentation.stripRect.inflate(4).contains(line.boundingBox.center),
            )
            .toList(growable: false);

        if (StackedVerticalOcrHelper.shouldAcceptRecovery(
          recoveredLines: mappedLines,
          existingLinesInStrip: existingInStrip,
        )) {
          replacedStrips.add(segmentation.stripRect);
          recoveredLines.addAll(mappedLines);
        }
      }

      if (recoveredLines.isEmpty) return basePage;
      return StackedVerticalOcrHelper.mergeIntoPage(
        basePage: basePage,
        replacedStrips: replacedStrips,
        recoveredLines: recoveredLines,
      );
    } catch (e) {
      debugPrint(
        '[OcrService] Pemulihan teks vertikal bertumpuk gagal: ${e.runtimeType}',
      );
      return basePage;
    } finally {
      decoded?.dispose();
    }
  }

  /// Menjalankan [_engine.recognize] pada byte sementara yang langsung dihapus
  /// di blok `finally` (zero persistent storage).
  Future<OcrPage> _recognizeEphemeralBytes(
    Uint8List imageBytes, {
    required Directory tempDir,
  }) async {
    File? tempFile;
    try {
      final tempPath =
          '${tempDir.path}/ocr_ephemeral_strip_${DateTime.now().microsecondsSinceEpoch}.png';
      tempFile = File(tempPath);
      await tempFile.writeAsBytes(imageBytes);
      return await _engine.recognize(tempPath).timeout(_passTimeout);
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Membandingkan hasil kandidat rotasi terhadap pass 1 dengan sinyal kualitas
  /// bacaan nyata, sehingga rotasi 180° tidak pernah menang palsu pada foto
  /// landscape yang sudah tegak.
  @visibleForTesting
  static bool isRotatedCandidateBetter({
    required OcrResult pass1,
    required ImageOrientationAnalysis pass1Analysis,
    required OcrResult candidate,
    required ImageOrientationAnalysis candidateAnalysis,
    required int degrees,
  }) {
    if (candidate.fullText.trim().isEmpty) return false;
    if (candidateAnalysis.confidence < 0.4) return false;

    final pass1Chars = _nonSpaceCharCount(pass1.rawLines);
    final candidateChars = _nonSpaceCharCount(candidate.rawLines);
    if (candidateChars == 0) return false;
    if (pass1Chars == 0) return true;

    final pass1Conf = _averageLineConfidence(pass1.rawLines);
    final candidateConf = _averageLineConfidence(candidate.rawLines);

    if (degrees == 180) {
      // Sudut quad dari detektor tidak bisa membedakan 0° vs 180° secara
      // terpisah, sehingga rotasi 180° wajib didukung sinyal nyata:
      // 1) Pass 1 dominan upsideDown dan kandidat menjadi tegak tanpa hilang
      //    banyak teks / confidence anjlok; ATAU
      // 2) Confidence recognizer naik signifikan; ATAU
      // 3) Jumlah karakter terbaca naik drastis dengan confidence sehat.
      final pass1IsUpsideDown =
          pass1Analysis.dominantOrientation == TextOrientation.upsideDown;
      final candidateIsUp =
          candidateAnalysis.dominantOrientation == TextOrientation.up;
      if (pass1IsUpsideDown && candidateIsUp) {
        final keepsText = candidateChars >= (pass1Chars * 0.75).floor();
        final keepsConf =
            pass1Conf == null ||
            candidateConf == null ||
            candidateConf >= pass1Conf - 0.08;
        if (keepsText && keepsConf) return true;
      }

      if (pass1Conf != null && candidateConf != null) {
        if (candidateConf > pass1Conf + 0.08 &&
            candidateChars >= (pass1Chars * 0.85).floor()) {
          return true;
        }
        if (candidateChars > (pass1Chars * 1.35).ceil() &&
            candidateConf >= 0.70 &&
            candidateConf >= pass1Conf - 0.03) {
          return true;
        }
        return false;
      }

      return candidateAnalysis.uprightShare > pass1Analysis.uprightShare + 0.15 &&
          candidateChars >= pass1Chars;
    }

    // Rotasi 90° / 270°: orientasi tegak harus menguat dan kualitas bacaan
    // tidak boleh turun tajam.
    final uprightImproved =
        candidateAnalysis.uprightShare > pass1Analysis.uprightShare + 0.05;
    if (!uprightImproved) {
      // Tetap izinkan jika confidence naik tajam (mis. teks miring gagal baca
      // di pass 1 namun terbaca sangat yakin setelah diputar 90°/270°).
      if (pass1Conf != null &&
          candidateConf != null &&
          candidateConf > pass1Conf + 0.15 &&
          candidateChars >= pass1Chars) {
        return true;
      }
      return false;
    }

    if (pass1Conf != null && candidateConf != null) {
      if (candidateConf < pass1Conf - 0.08) return false;
      if (candidateChars < (pass1Chars * 0.7).floor() &&
          candidateConf <= pass1Conf + 0.05) {
        return false;
      }
    }
    return true;
  }

  static int _nonSpaceCharCount(List<OcrLineData> lines) {
    var count = 0;
    for (final line in lines) {
      count += line.text.replaceAll(RegExp(r'\s+'), '').length;
    }
    return count;
  }

  static double? _averageLineConfidence(List<OcrLineData> lines) {
    var sum = 0.0;
    var count = 0;
    for (final line in lines) {
      final c = line.confidence;
      if (c != null && c.isFinite) {
        sum += c;
        count++;
      }
    }
    return count == 0 ? null : sum / count;
  }

  /// Hasil pass pertama disimpan di sini agar tetap bisa dipakai ketika pass
  /// rotasi opsional kehabisan waktu. Tanpa ini, teks yang sudah terbaca ikut
  /// terbuang dan pengguna diminta memotret ulang tanpa alasan.
  @visibleForTesting
  static OcrResult resolveTimeoutFallback(OcrResult? pass1) {
    if (pass1 != null && pass1.fullText.trim().isNotEmpty) {
      return pass1;
    }
    return OcrResult.failed(OcrFailureType.timeout);
  }

  /// Mengekstrak teks lengkap beserta koordinat bounding box setiap elemen dari RAM (Uint8List).
  /// Membaca gambar asli dan mencoba rotasi berdasarkan bukti orientasi saja.
  Future<OcrResult> processImageWithCoordinates(
    Uint8List bytes, {
    Map<String, Object?> captureMetadata = const {},
  }) async {
    final checkpoint = _PassCheckpoint();
    try {
      return await _processImageWithCoordinates(
        bytes,
        captureMetadata: captureMetadata,
        checkpoint: checkpoint,
      ).timeout(_totalTimeout);
    } on TimeoutException {
      return resolveTimeoutFallback(checkpoint.pass1);
    }
  }

  Future<OcrResult> _processImageWithCoordinates(
    Uint8List bytes, {
    required Map<String, Object?> captureMetadata,
    required _PassCheckpoint checkpoint,
  }) async {
    if (_isDisposed) return OcrResult.empty;
    final totalStopwatch = Stopwatch()..start();

    try {
      final imageSize = await ImageDimensionHelper.getImageSize(bytes);
      final inputMetrics = <String, Object?>{...captureMetadata};
      if (kDebugMode && DebugOcrConfig.enableDiagnostics) {
        final timer = Stopwatch()..start();
        try {
          inputMetrics['imageAnalysis'] = await ImageBlurDetector.measure(
            bytes,
          );
        } catch (e) {
          inputMetrics['imageAnalysisError'] = e.runtimeType.toString();
        }
        inputMetrics['analysisDurationMs'] = timer.elapsedMilliseconds;
      }

      Directory tempDir;
      try {
        tempDir = await getTemporaryDirectory();
      } catch (_) {
        tempDir = Directory.systemTemp;
      }

      // K0: Siapkan pengumpul diagnostik. Nonaktif di release.
      final diagnostics = OcrDiagnosticCollector.create(
        photoBytes: bytes,
        photoPixelSize: imageSize,
        cameraPreset: captureMetadata['cameraPreset'] as String? ?? 'unknown',
        exifOrientation: ImageDimensionHelper.getExifOrientation(bytes),
        deviceOrientation: captureMetadata['deviceOrientation'] as String?,
        inputMetrics: inputMetrics,
      );
      final List<OcrPassRecord> passRecords = [];

      // Perkecil citra sekali sebelum semua pass. Citra 12 MP membuat decode
      // dan inferensi menumpuk memori sampai proses dimatikan sistem.
      final ocrBytes = await OcrPreprocessor.downscaleForOcr(bytes);
      final ocrSize = await ImageDimensionHelper.getImageSize(ocrBytes);
      final recognizedSize = ocrSize.width > 0 && ocrSize.height > 0
          ? ocrSize
          : imageSize;
      inputMetrics['recognizedImageSize'] = {
        'width': recognizedSize.width,
        'height': recognizedSize.height,
      };

      // Pass 1: Citra asli (plus pemulihan strip vertikal bertumpuk bila perlu)
      final pass1Result = await _recognizeSinglePass(
        imageBytes: ocrBytes,
        imageSize: imageSize,
        recognizedSize: recognizedSize,
        tempDir: tempDir,
        passName: 'pass1_original',
        passRecords: passRecords,
        enableStackedVerticalRecovery: true,
      );
      checkpoint.pass1 = pass1Result;

      final pass1Analysis = TextOrientationAnalyzer.analyze(
        pass1Result.rawLines,
      );
      if (kDebugMode && DebugOcrConfig.enableDiagnostics) {
        inputMetrics['verticalCandidate'] = await compute(
          VerticalTextDetector.hasStrongCandidate,
          pass1Result.rawLines,
        );
      }
      final pass1AvgConf = _averageLineConfidence(pass1Result.rawLines);
      final lowRecognitionQuality =
          pass1Result.rawLines.isNotEmpty &&
          pass1AvgConf != null &&
          pass1AvgConf < 0.65;
      inputMetrics['lowRecognitionQuality'] = lowRecognitionQuality;
      inputMetrics['orientationAnalysis'] = pass1Analysis.toJson();

      // Kolom vertikal bertumpuk yang sudah terbaca tegak (seperti D/O/R/O/N/G)
      // tidak boleh memicu rotasi 90°/270° pada seluruh citra.
      final orientationPlan = ImageOrientationAnalyzer.plan(
        pass1Analysis,
        verticalCandidate: false,
        lowRecognitionQuality: lowRecognitionQuality,
      );
      inputMetrics['orientationPlan'] = orientationPlan.toJson();

      if (!orientationPlan.needsRecognition) {
        return _attachDiagnostics(
          diagnostics: diagnostics,
          result: pass1Result,
          imageSize: imageSize,
          passRecords: passRecords,
          totalStopwatch: totalStopwatch,
        );
      }

      OcrResult bestResult = pass1Result;

      // Kandidat rotasi berasal dari bukti orientasi teks, bukan rasio citra.
      // Urutan diprioritaskan berdasarkan orientasi perangkat bila tersedia
      // agar sudut yang paling mungkin dicoba duluan tanpa menghapus fallback.
      if (orientationPlan.needsRecognition) {
        final orderedCandidates = _prioritizeRotationCandidates(
          orientationPlan.candidateRotations,
          captureMetadata['deviceOrientation'] as String?,
        );
        for (final degrees in orderedCandidates) {
          if (_isDisposed) break;
          final timer = Stopwatch()..start();
          try {
            final rotated = await OcrPreprocessor.rotate(ocrBytes, degrees);
            final rotatedSize = degrees == 180
                ? recognizedSize
                : Size(recognizedSize.height, recognizedSize.width);
            final rotatedOriginalSize = degrees == 180
                ? imageSize
                : Size(imageSize.height, imageSize.width);
            final candidate = await _recognizeSinglePass(
              imageBytes: rotated,
              imageSize: rotatedOriginalSize,
              recognizedSize: rotatedSize,
              tempDir: tempDir,
              passName: 'orientation_$degrees',
              passRecords: passRecords,
              passStopwatch: timer,
              rotationDegrees: degrees,
            );
            final candidateAnalysis = TextOrientationAnalyzer.analyze(
              candidate.rawLines,
            );
            final candidateBetter = isRotatedCandidateBetter(
              pass1: pass1Result,
              pass1Analysis: pass1Analysis,
              candidate: candidate,
              candidateAnalysis: candidateAnalysis,
              degrees: degrees,
            );
            if (candidateBetter) {
              bestResult = OrientationTransform.mapResultBack(
                candidate,
                imageSize,
                degrees,
              );
              inputMetrics['appliedOrientationRotation'] = degrees;
              break;
            }
          } catch (e) {
            debugPrint(
              '[OcrService] Orientation rotation $degrees failed: ${e.runtimeType}',
            );
          }
        }
      }

      return _attachDiagnostics(
        diagnostics: diagnostics,
        result: bestResult,
        imageSize: imageSize,
        passRecords: passRecords,
        totalStopwatch: totalStopwatch,
      );
    } on TimeoutException catch (e) {
      debugPrint('[OcrService] OCR melewati batas waktu: $e');
      return OcrResult.failed(OcrFailureType.timeout);
    } catch (e) {
      debugPrint('[OcrService] Ekstraksi OCR berkoordinat gagal: $e');
      return OcrResult.failed();
    }
  }

  /// Menyusun laporan diagnostik (K0) untuk satu foto dan melampirkannya
  /// ke [OcrResult] via [OcrResult.diagnosticJson].
  OcrResult _attachDiagnostics({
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

  /// Mengurutkan kandidat rotasi agar sudut yang sesuai orientasi perangkat
  /// dicoba terlebih dahulu tanpa menghapus kandidat fallback lainnya.
  static List<int> _prioritizeRotationCandidates(
    List<int> candidates,
    String? deviceOrientation,
  ) {
    if (candidates.length <= 1 || deviceOrientation == null) {
      return candidates;
    }
    final normalized = deviceOrientation.toLowerCase();
    int? preferred;
    if (normalized.contains('landscapeleft')) {
      preferred = 90;
    } else if (normalized.contains('landscaperight')) {
      preferred = 270;
    } else if (normalized.contains('portraitdown')) {
      preferred = 180;
    }
    if (preferred == null || !candidates.contains(preferred)) {
      return candidates;
    }
    return [preferred, ...candidates.where((d) => d != preferred)];
  }

  /// Membebaskan memori native milik mesin OCR aktif.
  Future<void> dispose() async {
    _isDisposed = true;
    try {
      await _engine.dispose();
    } catch (e) {
      debugPrint('[OcrService] Gagal menutup mesin OCR: $e');
    }
  }
}

/// Menyimpan hasil pass pertama agar masih bisa dipakai bila proses total
/// kehabisan waktu pada pass rotasi opsional berikutnya.
class _PassCheckpoint {
  OcrResult? pass1;
}
