import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/orientation_transform.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';

/// Selektor kandidat rotasi dan pemicu pemulihan strip vertikal untuk [OcrService].
///
/// Alur Koreksi Orientasi OCR:
/// 1. [OcrService] menganalisis pass 1 via [TextOrientationAnalyzer] dan [ImageOrientationAnalyzer].
/// 2. [OcrRotationSelector] *(di sini)* memprioritaskan sudut kandidat, menjalankan uji rotasi, dan membandingkan kualitas bacaan nyata.
/// 3. [OrientationTransform] memetakan koordinat pemenang kembali ke ruang citra asli.
class OcrRotationSelector {
  const OcrRotationSelector._();

  /// Menentukan apakah perlu mengecek strip teks vertikal bertumpuk (seperti
  /// papan `D/O/R/O/N/G`) yang gagal dikenali pada pass standar.
  static bool shouldAttemptStackedVerticalRecovery(List<OcrLineData> lines) {
    if (lines.isEmpty || lines.length <= 3) return true;
    if (StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(lines)) {
      return true;
    }
    final avgConf = averageLineConfidence(lines);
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

  /// Membandingkan hasil kandidat rotasi terhadap pass 1 dengan sinyal kualitas
  /// bacaan nyata agar rotasi 180° tidak pernah menang palsu pada foto tegak.
  static bool isRotatedCandidateBetter({
    required OcrResult pass1,
    required ImageOrientationAnalysis pass1Analysis,
    required OcrResult candidate,
    required ImageOrientationAnalysis candidateAnalysis,
    required int degrees,
  }) {
    if (candidate.fullText.trim().isEmpty) return false;
    if (candidateAnalysis.confidence < 0.4) return false;

    final pass1Chars = nonSpaceCharCount(pass1.rawLines);
    final candidateChars = nonSpaceCharCount(candidate.rawLines);
    if (candidateChars == 0) return false;
    if (pass1Chars == 0) return true;

    final pass1Conf = averageLineConfidence(pass1.rawLines);
    final candidateConf = averageLineConfidence(candidate.rawLines);

    if (degrees == 180) {
      return _is180CandidateBetter(
        pass1Analysis: pass1Analysis,
        candidateAnalysis: candidateAnalysis,
        pass1Chars: pass1Chars,
        candidateChars: candidateChars,
        pass1Conf: pass1Conf,
        candidateConf: candidateConf,
      );
    }

    return _isQuarterTurnCandidateBetter(
      pass1Analysis: pass1Analysis,
      candidateAnalysis: candidateAnalysis,
      pass1Chars: pass1Chars,
      candidateChars: candidateChars,
      pass1Conf: pass1Conf,
      candidateConf: candidateConf,
    );
  }

  static bool _is180CandidateBetter({
    required ImageOrientationAnalysis pass1Analysis,
    required ImageOrientationAnalysis candidateAnalysis,
    required int pass1Chars,
    required int candidateChars,
    required double? pass1Conf,
    required double? candidateConf,
  }) {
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

  static bool _isQuarterTurnCandidateBetter({
    required ImageOrientationAnalysis pass1Analysis,
    required ImageOrientationAnalysis candidateAnalysis,
    required int pass1Chars,
    required int candidateChars,
    required double? pass1Conf,
    required double? candidateConf,
  }) {
    final uprightImproved =
        candidateAnalysis.uprightShare > pass1Analysis.uprightShare + 0.05;
    if (!uprightImproved) {
      return pass1Conf != null &&
          candidateConf != null &&
          candidateConf > pass1Conf + 0.15 &&
          candidateChars >= pass1Chars;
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

  /// Mengurutkan kandidat rotasi agar sudut sesuai orientasi perangkat dicoba dulu.
  static List<int> prioritizeCandidates(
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

  /// Mencoba kandidat rotasi secara berurutan dan mengembalikan hasil terbaik.
  static Future<OcrResult> selectBestRotatedResult({
    required OcrResult pass1Result,
    required ImageOrientationAnalysis pass1Analysis,
    required List<int> candidateRotations,
    required String? deviceOrientation,
    required Uint8List ocrBytes,
    required Size imageSize,
    required Size recognizedSize,
    required bool Function() isDisposed,
    required Future<OcrResult> Function({
      required Uint8List rotatedBytes,
      required Size rotatedOriginalSize,
      required Size rotatedRecognizedSize,
      required int degrees,
      required Stopwatch timer,
    })
    recognizeCandidate,
    required Map<String, Object?> inputMetrics,
  }) async {
    final orderedCandidates = prioritizeCandidates(
      candidateRotations,
      deviceOrientation,
    );
    for (final degrees in orderedCandidates) {
      if (isDisposed()) break;
      final timer = Stopwatch()..start();
      try {
        final rotated = await OcrPreprocessor.rotate(ocrBytes, degrees);
        final rotatedSize = degrees == 180
            ? recognizedSize
            : Size(recognizedSize.height, recognizedSize.width);
        final rotatedOriginalSize = degrees == 180
            ? imageSize
            : Size(imageSize.height, imageSize.width);
        final candidate = await recognizeCandidate(
          rotatedBytes: rotated,
          rotatedOriginalSize: rotatedOriginalSize,
          rotatedRecognizedSize: rotatedSize,
          degrees: degrees,
          timer: timer,
        );
        final candidateAnalysis = TextOrientationAnalyzer.analyze(
          candidate.rawLines,
        );
        final isBetter = isRotatedCandidateBetter(
          pass1: pass1Result,
          pass1Analysis: pass1Analysis,
          candidate: candidate,
          candidateAnalysis: candidateAnalysis,
          degrees: degrees,
        );
        if (isBetter) {
          inputMetrics['appliedOrientationRotation'] = degrees;
          return OrientationTransform.mapResultBack(
            candidate,
            imageSize,
            degrees,
          );
        }
      } catch (e) {
        debugPrint(
          '[OcrService] Orientation rotation $degrees failed: ${e.runtimeType}',
        );
      }
    }
    return pass1Result;
  }

  /// Menghitung total karakter non-spasi dari seluruh baris OCR.
  static int nonSpaceCharCount(List<OcrLineData> lines) {
    var count = 0;
    for (final line in lines) {
      count += line.text.replaceAll(RegExp(r'\s+'), '').length;
    }
    return count;
  }

  /// Menghitung rata-rata confidence baris OCR yang bernilai finite.
  static double? averageLineConfidence(List<OcrLineData> lines) {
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
}
