import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/camera/image_blur_detector.dart';
import 'package:eye_lens/services/ocr/image_orientation_analyzer.dart';
import 'package:eye_lens/services/ocr/ocr_diagnostic_collector.dart';
import 'package:eye_lens/services/ocr/gemini_ocr_api_service.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/ocr_result_builder.dart';
import 'package:eye_lens/services/ocr/ocr_rotation_selector.dart';
import 'package:eye_lens/services/ocr/orientation_transform.dart';
import 'package:eye_lens/services/ocr/paddle_ocr_engine.dart';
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

  /// Membangun [OcrResult] dari hasil OCR online Gemini.
  ///
  /// Baris dengan kotak valid memakai posisi aslinya (0-1000 dipetakan ke
  /// piksel gambar preview) agar select ala Lens menempel ke teks. Baris
  /// tanpa kotak valid memakai kotak tumpuk rata perilaku lama hanya untuk
  /// baris itu, teksnya tidak pernah dibuang.
  ///
  /// Foto miring disusun dalam posisi tegak lalu dipetakan balik, sama seperti
  /// jalur offline. Tiap baris jadi satu blok agar kolom tabel tidak tercampur.
  Future<OcrResult> processImageWithGemini(
    Uint8List bytes,
    GeminiOcrResult result, {
    Map<String, Object?> captureMetadata = const {},
  }) async {
    if (_isDisposed) return OcrResult.empty;

    try {
      final imageSize = await ImageDimensionHelper.getImageSize(bytes);

      if (result.text.trim().isEmpty ||
          imageSize.width <= 0 ||
          imageSize.height <= 0) {
        return OcrResult.empty;
      }

      // Tanpa saring teks: baris hasil OCR dipertahankan apa adanya.
      final lines = result.lines.isNotEmpty
          ? result.lines
          : [
              for (final text in result.text.split('\n'))
                GeminiOcrLine(text: text),
            ];

      final rotation = await _sidewaysRotation(
        bytes,
        lines,
        imageSize,
        captureMetadata,
      );
      if (_isDisposed) return OcrResult.empty;

      final uprightSize = rotation == 0
          ? imageSize
          : Size(imageSize.height, imageSize.width);
      final fallbackLineHeight = uprightSize.height / lines.length;

      Rect boxFor(int index, GeminiOcrLine line) {
        final box = line.box;
        if (box == null) {
          return Rect.fromLTWH(
            0,
            index * fallbackLineHeight,
            uprightSize.width,
            fallbackLineHeight,
          );
        }
        final pixels = _geminiPixelBox(box, imageSize);
        return rotation == 0
            ? pixels
            : OrientationTransform.rotateBox(pixels, imageSize, rotation);
      }

      // Kotak diputar tegak sebelum dipecah per kata, karena pemecah kata
      // membagi kotak secara mendatar.
      final page = OcrPage(
        blocks: [
          for (var i = 0; i < lines.length; i++)
            _singleLineBlock(lines[i].text, boxFor(i, lines[i])),
        ],
      );

      final upright = await OcrResultBuilder.build(
        recognizedText: fillMissingWordBoxes(page),
        imageSize: uprightSize,
      );
      return rotation == 0
          ? upright
          : OrientationTransform.mapResultBack(upright, imageSize, rotation);
    } catch (e) {
      debugPrint('[OcrService] Gemini result conversion failed: $e');
      return OcrResult.failed();
    }
  }

  /// Rotasi koreksi (90 atau 270) untuk foto miring pada mode online.
  ///
  /// Gemini tidak mengirim sudut dan kotaknya saja tidak membedakan miring ke
  /// kanan atau ke kiri, jadi arahnya diambil dari mesin offline. Mesin itu
  /// hanya dijalankan bila mayoritas teks berada di kotak berdiri.
  Future<int> _sidewaysRotation(
    Uint8List bytes,
    List<GeminiOcrLine> lines,
    Size imageSize,
    Map<String, Object?> captureMetadata,
  ) async {
    var total = 0;
    var standing = 0;
    for (final line in lines) {
      final box = line.box;
      final chars = line.text.replaceAll(RegExp(r'\s'), '').length;
      if (box == null || chars < 2) continue;
      final pixels = _geminiPixelBox(box, imageSize);
      total += chars;
      if (pixels.height >= pixels.width * 1.6) standing += chars;
    }
    if (standing * 2 <= total) return 0;

    final local = await processImageWithCoordinates(
      bytes,
      captureMetadata: captureMetadata,
    );
    final degrees = local.appliedOrientationRotation != 0
        ? local.appliedOrientationRotation
        : TextOrientationAnalyzer.analyze(
            local.rawLines,
          ).dominantOrientation.correctionDegrees;
    return degrees == 90 || degrees == 270 ? degrees : 0;
  }

  static Rect _geminiPixelBox(List<int> box, Size imageSize) {
    final [ymin, xmin, ymax, xmax] = box;
    return Rect.fromLTRB(
      xmin / 1000 * imageSize.width,
      ymin / 1000 * imageSize.height,
      xmax / 1000 * imageSize.width,
      ymax / 1000 * imageSize.height,
    );
  }

  static OcrBlock _singleLineBlock(String text, Rect box) => OcrBlock(
    text: text,
    boundingBox: box,
    lines: [OcrLine(text: text, boundingBox: box)],
  );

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

      Future<OcrResult> recognizeCandidate({
        required Uint8List rotatedBytes,
        required Size rotatedOriginalSize,
        required Size rotatedRecognizedSize,
        required int degrees,
        required Stopwatch timer,
      }) => _recognizeSinglePass(
        imageBytes: rotatedBytes,
        imageSize: rotatedOriginalSize,
        recognizedSize: rotatedRecognizedSize,
        tempDir: tempDir,
        passName: 'orientation_$degrees',
        passRecords: passRecords,
        passStopwatch: timer,
        rotationDegrees: degrees,
      );

      final tried = <int, OcrResult>{};
      final selected = orientationPlan.needsRecognition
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
              recognizeCandidate: recognizeCandidate,
              tried: tried,
            )
          : pass1Result;
      // Bila cek ulang di bawah melewati batas waktu, hasil ini yang dipakai.
      checkpoint.pass1 = selected;

      final bestResult = await OcrRotationSelector.verifyOrientation(
        pass1Result: pass1Result,
        current: selected,
        tried: tried,
        ocrBytes: ocrBytes,
        imageSize: imageSize,
        recognizedSize: recognizedSize,
        isDisposed: () => _isDisposed,
        recognizeCandidate: recognizeCandidate,
        inputMetrics: inputMetrics,
      );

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
