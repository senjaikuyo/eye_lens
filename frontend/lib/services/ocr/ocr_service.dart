import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:path_provider/path_provider.dart';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/camera/image_blur_detector.dart';
import 'package:eye_lens/services/ocr/image_orientation_analyzer.dart';
import 'package:eye_lens/services/ocr/ocr_diagnostic_collector.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/ocr_result_builder.dart';
import 'package:eye_lens/services/ocr/ocr_rotation_selector.dart';
import 'package:eye_lens/services/ocr/orientation_transform.dart';
import 'package:eye_lens/services/ocr/paddle_ocr_engine.dart';
import 'package:eye_lens/services/ocr/small_text_ocr_helper.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';
import 'package:eye_lens/services/ocr/vertical_text_detector.dart';
import 'package:eye_lens/services/ocr/word_box_splitter.dart';
import 'package:eye_lens/utils/image_dimension_helper.dart';

/// Service utama untuk ekstraksi karakter teks on-device menggunakan [OcrEngine].
///
/// Alur Scan & OCR Langkah 2 dari 4:
/// 1. [ScanningScreen] / [ScanCaptureController]
/// 2. [OcrService] *(di sini)* — dibantu [OcrResultBuilder], [OcrRotationSelector], [StackedVerticalOcrHelper], dan [TextFormatter]
/// 3. [HistoryProvider]
/// 4. [SpeechScreen]
///
/// Menjaga privasi dengan memproses citra lewat file sementara ephemeral yang
/// selalu dihapus di blok `finally` (0 byte penulisan permanen di gawai).
class OcrService {
  static const Duration _passTimeout = Duration(seconds: 45);
  static const Duration _totalTimeout = Duration(seconds: 90);
  final OcrEngine _engine;
  bool _isDisposed = false;

  OcrService({OcrEngine? engine}) : _engine = engine ?? defaultEngine();

  /// Mesin OCR bawaan (PaddleOCR PP-OCRv5) bila pemanggil tidak menentukan sendiri.
  static OcrEngine defaultEngine() => PaddleOcrEngine();

  /// Menyiapkan model PP-OCRv5 di background agar scan pertama tanpa cold-start delay.
  Future<void> prewarm() async {
    if (_isDisposed) return;
    final engine = _engine;
    if (engine is! PaddleOcrEngine) return;
    try {
      await engine.ensureModels();
    } catch (e) {
      debugPrint('[OcrService] Model prewarm failed: ${e.runtimeType}');
    }
  }

  /// Membangun [OcrResult] lengkap dari [OcrPage] dan [imageSize].
  @visibleForTesting
  static Future<OcrResult> buildOcrResult({
    required OcrPage recognizedText,
    required Size imageSize,
  }) => OcrResultBuilder.build(
    recognizedText: recognizedText,
    imageSize: imageSize,
  );

  /// Membersihkan sisa file cache sementara `ocr_ephemeral_*` saat aplikasi dimulai.
  static Future<void> purgeOrphanedCache() async {
    try {
      final tempDir = await _resolveTempDir();
      if (!await tempDir.exists()) return;
      for (final entity in tempDir.listSync()) {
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

  /// Membandingkan hasil kandidat rotasi terhadap pass 1 dengan sinyal kualitas nyata.
  @visibleForTesting
  static bool isRotatedCandidateBetter({
    required OcrResult pass1,
    required ImageOrientationAnalysis pass1Analysis,
    required OcrResult candidate,
    required ImageOrientationAnalysis candidateAnalysis,
    required int degrees,
  }) => OcrRotationSelector.isRotatedCandidateBetter(
    pass1: pass1,
    pass1Analysis: pass1Analysis,
    candidate: candidate,
    candidateAnalysis: candidateAnalysis,
    degrees: degrees,
  );

  /// Mempertahankan hasil pass pertama bila pass rotasi opsional kehabisan waktu.
  @visibleForTesting
  static OcrResult resolveTimeoutFallback(OcrResult? pass1) =>
      OcrResultBuilder.resolveTimeoutFallback(pass1);

  /// Mengekstrak teks lengkap beserta koordinat bounding box dari RAM ([Uint8List]).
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
      final inputMetrics = await _collectInitialMetrics(bytes, captureMetadata);
      final tempDir = await _resolveTempDir();

      final diagnostics = OcrDiagnosticCollector.create(
        photoBytes: bytes,
        photoPixelSize: imageSize,
        cameraPreset: captureMetadata['cameraPreset'] as String? ?? 'unknown',
        exifOrientation: ImageDimensionHelper.getExifOrientation(bytes),
        deviceOrientation: captureMetadata['deviceOrientation'] as String?,
        inputMetrics: inputMetrics,
      );
      final passRecords = <OcrPassRecord>[];

      final ocrBytes = await OcrPreprocessor.downscaleForOcr(bytes);
      final ocrSize = await ImageDimensionHelper.getImageSize(ocrBytes);
      final recognizedSize = ocrSize.width > 0 && ocrSize.height > 0
          ? ocrSize
          : imageSize;
      inputMetrics['recognizedImageSize'] = {
        'width': recognizedSize.width,
        'height': recognizedSize.height,
      };

      var pass1Result = await _recognizeSinglePass(
        imageBytes: ocrBytes,
        imageSize: imageSize,
        recognizedSize: recognizedSize,
        tempDir: tempDir,
        passName: 'pass1_original',
        passRecords: passRecords,
        enableStackedVerticalRecovery: true,
      );
      checkpoint.pass1 = pass1Result;

      // Jalur kedua teks kecil: hanya bila pass pertama sedikit dan citra
      // asli menyimpan detail yang hilang saat diperkecil ke 1280 px.
      final smallTextResult = await _recoverSmallText(
        originalBytes: bytes,
        imageSize: imageSize,
        recognizedSize: recognizedSize,
        pass1Result: pass1Result,
        tempDir: tempDir,
        passRecords: passRecords,
      );
      if (smallTextResult != null) {
        pass1Result = smallTextResult;
        checkpoint.pass1 = pass1Result;
      }

      final pass1Analysis = TextOrientationAnalyzer.analyze(
        pass1Result.rawLines,
      );
      if (kDebugMode && DebugOcrConfig.enableDiagnostics) {
        inputMetrics['verticalCandidate'] = await compute(
          VerticalTextDetector.hasStrongCandidate,
          pass1Result.rawLines,
        );
      }

      final pass1AvgConf = OcrRotationSelector.averageLineConfidence(
        pass1Result.rawLines,
      );
      final lowRecognitionQuality =
          pass1Result.rawLines.isNotEmpty &&
          pass1AvgConf != null &&
          pass1AvgConf < 0.65;
      inputMetrics['lowRecognitionQuality'] = lowRecognitionQuality;
      inputMetrics['orientationAnalysis'] = pass1Analysis.toJson();

      final orientationPlan = ImageOrientationAnalyzer.plan(
        pass1Analysis,
        verticalCandidate: false,
        lowRecognitionQuality: lowRecognitionQuality,
      );
      inputMetrics['orientationPlan'] = orientationPlan.toJson();

      final bestResult = orientationPlan.needsRecognition
          ? await OcrRotationSelector.selectBestRotatedResult(
              pass1Result: pass1Result,
              pass1Analysis: pass1Analysis,
              candidateRotations: orientationPlan.candidateRotations,
              deviceOrientation:
                  captureMetadata['deviceOrientation'] as String?,
              ocrBytes: ocrBytes,
              imageSize: imageSize,
              recognizedSize: recognizedSize,
              isDisposed: () => _isDisposed,
              inputMetrics: inputMetrics,
              recognizeCandidate:
                  ({
                    required rotatedBytes,
                    required rotatedOriginalSize,
                    required rotatedRecognizedSize,
                    required degrees,
                    required timer,
                  }) => _recognizeSinglePass(
                    imageBytes: rotatedBytes,
                    imageSize: rotatedOriginalSize,
                    recognizedSize: rotatedRecognizedSize,
                    tempDir: tempDir,
                    passName: 'orientation_$degrees',
                    passRecords: passRecords,
                    passStopwatch: timer,
                    rotationDegrees: degrees,
                  ),
            )
          : pass1Result;

      return OcrResultBuilder.attachDiagnostics(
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

  /// Jalur OCR kedua untuk teks kecil yang hilang pada pass pertama.
  ///
  /// Mengembalikan hasil gabungan tile bila terbukti lebih kaya dari
  /// [pass1Result], atau null bila jalur ini tidak layak dicoba / gagal /
  /// tidak lebih baik, sehingga perilaku dokumen normal tidak berubah.
  Future<OcrResult?> _recoverSmallText({
    required Uint8List originalBytes,
    required Size imageSize,
    required Size recognizedSize,
    required OcrResult pass1Result,
    required Directory tempDir,
    required List<OcrPassRecord> passRecords,
  }) async {
    final originalLongest = imageSize.longestSide;
    if (!SmallTextOcrHelper.shouldAttempt(
      pass1Lines: pass1Result.rawLines,
      originalLongest: originalLongest,
      recognizedLongest: recognizedSize.longestSide,
    )) {
      return null;
    }

    final stopwatch = Stopwatch()..start();
    ui.Image? source;
    try {
      final sourceBytes = await OcrPreprocessor.prepareForSmallText(
        originalBytes,
      );
      final sourceSize = await ImageDimensionHelper.getImageSize(sourceBytes);
      if (sourceSize.width <= 0 || sourceSize.height <= 0) return null;

      final scaleToSource = originalLongest > 0
          ? sourceSize.longestSide / originalLongest
          : 1.0;
      final region = SmallTextOcrHelper.planRegion(
        pass1Lines: pass1Result.rawLines,
        sourceSize: sourceSize,
        scaleToSource: scaleToSource,
      );
      final tiles = SmallTextOcrHelper.planTiles(region);
      if (tiles.isEmpty) return null;

      source = await decodeImageFromList(sourceBytes);
      final tileLines = <({Rect tile, List<OcrLine> lines})>[];
      for (final tile in tiles) {
        if (_isDisposed) return null;
        final tilePng = await SmallTextOcrHelper.cropTilePng(source, tile);
        if (tilePng == null) continue;
        final page = await _recognizeEphemeralBytes(tilePng, tempDir: tempDir);
        tileLines.add((
          tile: tile,
          lines: [for (final block in page.blocks) ...block.lines],
        ));
      }

      final recoveredLines = SmallTextOcrHelper.mergeTileLines(tileLines);
      if (!SmallTextOcrHelper.isRicher(
        recoveredLines: recoveredLines,
        pass1Lines: pass1Result.rawLines,
      )) {
        return null;
      }

      final page = OcrPage(
        blocks: [
          for (final line in recoveredLines)
            OcrBlock(
              text: line.text,
              boundingBox: line.boundingBox,
              lines: [line],
            ),
        ],
      );
      final raw = await buildOcrResult(
        recognizedText: fillMissingWordBoxes(page),
        imageSize: sourceSize,
      );
      final result = OrientationTransform.scaleResultToOriginal(
        raw,
        imageSize,
        sourceSize,
      );
      stopwatch.stop();
      passRecords.add(
        await OcrResultBuilder.buildPassRecord(
          passName: 'small_text_tiles',
          durationMs: stopwatch.elapsedMilliseconds,
          result: result,
          rotationDegrees: 0,
          imageBytes: sourceBytes,
        ),
      );
      return result;
    } catch (e) {
      debugPrint('[OcrService] Jalur teks kecil dilewati: ${e.runtimeType}');
      return null;
    } finally {
      source?.dispose();
    }
  }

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
          OcrRotationSelector.shouldAttemptStackedVerticalRecovery(
            raw.rawLines,
          )) {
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
          await OcrResultBuilder.buildPassRecord(
            passName: passName ?? 'pass',
            durationMs: localStopwatch.elapsedMilliseconds,
            result: result,
            rotationDegrees: rotationDegrees,
            imageBytes: imageBytes,
          ),
        );
      }
      return result;
    } finally {
      await _deleteFileQuietly(tempFile);
    }
  }

  Future<OcrPage> _recoverStackedVerticalStrips({
    required OcrPage basePage,
    required List<OcrLineData> pass1Lines,
    required Uint8List imageBytes,
    required Size recognizedSize,
    required String sourceTempPath,
    required Directory tempDir,
  }) async {
    try {
      final detectedRegions = await _detectRegionsSafe(sourceTempPath);
      return await StackedVerticalOcrHelper.recoverStripsInImage(
        basePage: basePage,
        pass1Lines: pass1Lines,
        detectedRegions: detectedRegions,
        imageBytes: imageBytes,
        recognizedSize: recognizedSize,
        isDisposed: () => _isDisposed,
        recognizeCanvasBytes: (pngBytes) =>
            _recognizeEphemeralBytes(pngBytes, tempDir: tempDir),
      );
    } catch (e) {
      debugPrint(
        '[OcrService] Pemulihan teks vertikal bertumpuk gagal: ${e.runtimeType}',
      );
      return basePage;
    }
  }

  Future<List<Rect>> _detectRegionsSafe(String sourceTempPath) async {
    final engine = _engine;
    if (engine is! TextRegionOcrEngine) return const [];
    try {
      return await (engine as TextRegionOcrEngine)
          .detectRegions(sourceTempPath)
          .timeout(_passTimeout);
    } catch (e) {
      debugPrint(
        '[OcrService] Deteksi region vertikal dilewati: ${e.runtimeType}',
      );
      return const [];
    }
  }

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
      await _deleteFileQuietly(tempFile);
    }
  }

  static Future<Map<String, Object?>> _collectInitialMetrics(
    Uint8List bytes,
    Map<String, Object?> captureMetadata,
  ) async {
    final metrics = <String, Object?>{...captureMetadata};
    if (!kDebugMode || !DebugOcrConfig.enableDiagnostics) return metrics;
    final timer = Stopwatch()..start();
    try {
      metrics['imageAnalysis'] = await ImageBlurDetector.measure(bytes);
    } catch (e) {
      metrics['imageAnalysisError'] = e.runtimeType.toString();
    }
    metrics['analysisDurationMs'] = timer.elapsedMilliseconds;
    return metrics;
  }

  static Future<Directory> _resolveTempDir() async {
    try {
      return await getTemporaryDirectory();
    } catch (_) {
      return Directory.systemTemp;
    }
  }

  static Future<void> _deleteFileQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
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

class _PassCheckpoint {
  OcrResult? pass1;
}
