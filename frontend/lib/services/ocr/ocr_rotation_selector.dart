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

  /// Baris dengan confidence di bawah nilai ini dianggap meragukan. Teks yang
  /// terbaca searah umumnya 0,97 ke atas; teks terbalik 0,64 - 0,84.
  static const double doubtfulLineConfidence = 0.9;

  /// Porsi karakter meragukan yang memicu cek ulang arah gambar.
  static const double doubtfulCharShare = 0.15;

  /// Porsi karakter yang terbaca yakin tetapi urutannya terbalik yang menandai
  /// gambar terbalik. Gambar yang sudah searah tidak memunculkan baris begini.
  static const double upsideDownCharShare = 0.25;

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
    Map<int, OcrResult>? tried,
  }) async {
    final orderedCandidates = prioritizeCandidates(
      candidateRotations,
      deviceOrientation,
    );
    for (final degrees in orderedCandidates) {
      if (isDisposed()) break;
      final timer = Stopwatch()..start();
      try {
        final candidate = await _recognizeRotated(
          degrees: degrees,
          ocrBytes: ocrBytes,
          imageSize: imageSize,
          recognizedSize: recognizedSize,
          recognizeCandidate: recognizeCandidate,
          timer: timer,
        );
        tried?[degrees] = OrientationTransform.mapResultBack(
          candidate,
          imageSize,
          degrees,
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

  /// Cek ulang arah bila hasil terpilih masih banyak yang meragukan.
  ///
  /// Bentuk kotak teks tegak dan terbalik sama persis, dan classifier bawaan
  /// mesin OCR tidak selalu membaliknya. Karena itu yang dibandingkan adalah
  /// bacaan nyatanya: arah lain dipakai hanya bila jelas lebih yakin.
  static Future<OcrResult> verifyOrientation({
    required OcrResult pass1Result,
    required OcrResult current,
    required Map<int, OcrResult> tried,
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
    bool needsCheck(OcrResult result) =>
        isReadUpsideDown(result) || hasDoubtfulText(result.rawLines);
    if (!needsCheck(current)) return current;

    var best = current;
    if (isBetterReading(best, pass1Result)) best = pass1Result;

    final rotations = isReadUpsideDown(current)
        ? [(current.appliedOrientationRotation + 180) % 360]
        : verificationRotations(
            current.rawLines,
            current.appliedOrientationRotation,
          );
    for (final degrees in rotations) {
      if (isDisposed() || !needsCheck(best)) break;
      if (degrees == 0) continue;
      try {
        final candidate =
            tried[degrees] ??
            OrientationTransform.mapResultBack(
              await _recognizeRotated(
                degrees: degrees,
                ocrBytes: ocrBytes,
                imageSize: imageSize,
                recognizedSize: recognizedSize,
                recognizeCandidate: recognizeCandidate,
                timer: Stopwatch()..start(),
              ),
              imageSize,
              degrees,
            );
        if (isBetterReading(best, candidate)) best = candidate;
      } catch (e) {
        debugPrint(
          '[OcrService] Orientation check $degrees failed: ${e.runtimeType}',
        );
      }
    }
    inputMetrics['appliedOrientationRotation'] =
        best.appliedOrientationRotation;
    return best;
  }

  /// True bila cukup banyak teks terbaca ragu, tanda arah gambar mungkin salah.
  /// Baris 1-2 karakter tidak dihitung ragu karena confidence-nya naik turun.
  static bool hasDoubtfulText(List<OcrLineData> lines) {
    var doubtful = 0;
    for (final line in lines) {
      final chars = nonSpaceCharCount([line]);
      final c = line.confidence;
      if (chars >= 3 && c != null && c < doubtfulLineConfidence) {
        doubtful += chars;
      }
    }
    final total = nonSpaceCharCount(lines);
    return total > 0 && doubtful / total >= doubtfulCharShare;
  }

  /// True bila banyak baris terbaca yakin tetapi urutan hurufnya terbalik pada
  /// arah baca hasil ini. Classifier mesin OCR membalik potongan baris satu per
  /// satu, sehingga teksnya benar namun urutan barisnya dari bawah ke atas.
  static bool isReadUpsideDown(OcrResult result) {
    final turns = result.appliedOrientationRotation ~/ 90;
    var flipped = 0;
    for (final line in result.rawLines) {
      final orientation = line.orientation?.orientation;
      final chars = nonSpaceCharCount([line]);
      if (orientation == null || chars < 3) continue;
      if ((line.confidence ?? 0) < doubtfulLineConfidence) continue;
      if ((orientation.quarterTurns + turns) % 4 == 2) flipped += chars;
    }
    final total = nonSpaceCharCount(result.rawLines);
    return total > 0 && flipped / total >= upsideDownCharShare;
  }

  /// Menentukan apakah [candidate] menggantikan [current] pada cek ulang arah.
  static bool isBetterReading(OcrResult current, OcrResult candidate) {
    final currentFlipped = isReadUpsideDown(current);
    final candidateFlipped = isReadUpsideDown(candidate);
    if (currentFlipped == candidateFlipped) {
      return isClearlyMoreReliable(current, candidate);
    }
    if (candidateFlipped) return false;

    final now = weightedLineConfidence(current.rawLines);
    final next = weightedLineConfidence(candidate.rawLines);
    return now != null &&
        next != null &&
        next >= now - 0.03 &&
        _keepsText(current, candidate);
  }

  static bool _keepsText(OcrResult current, OcrResult candidate) =>
      nonSpaceCharCount(candidate.rawLines) >=
      nonSpaceCharCount(current.rawLines) * 0.85;

  /// Arah lain yang layak dicoba, sebagai derajat koreksi terhadap gambar asli.
  ///
  /// Teks yang berdiri (kotak jauh lebih tinggi daripada lebar) dicoba 270 dan
  /// 90; teks mendatar cukup dibalik 180 dari arah yang sedang dipakai.
  static List<int> verificationRotations(List<OcrLineData> lines, int current) {
    var total = 0;
    var standing = 0;
    for (final line in lines) {
      final chars = nonSpaceCharCount([line]);
      if (chars < 2) continue;
      total += chars;
      final box = line.boundingBox;
      if (box.width > 0 && box.height / box.width >= 1.6) standing += chars;
    }
    final rotations = standing * 2 > total
        ? const [270, 90]
        : [(current + 180) % 360];
    return rotations.where((d) => d != current && d != 0).toList();
  }

  /// [candidate] baru menggantikan [current] bila jelas lebih yakin tanpa
  /// kehilangan banyak teks. Selisih kecil hanya diterima bila kandidat
  /// terbaca nyaris sempurna.
  static bool isClearlyMoreReliable(OcrResult current, OcrResult candidate) {
    final now = weightedLineConfidence(current.rawLines);
    final next = weightedLineConfidence(candidate.rawLines);
    if (now == null || next == null) return false;
    return _keepsText(current, candidate) &&
        next - now >= (next >= 0.95 ? 0.02 : 0.08);
  }

  /// Rata-rata confidence berbobot panjang teks.
  static double? weightedLineConfidence(List<OcrLineData> lines) {
    var sum = 0.0;
    var total = 0;
    for (final line in lines) {
      final c = line.confidence;
      if (c == null || !c.isFinite) continue;
      final chars = nonSpaceCharCount([line]);
      sum += c * chars;
      total += chars;
    }
    return total == 0 ? null : sum / total;
  }

  static Future<OcrResult> _recognizeRotated({
    required int degrees,
    required Uint8List ocrBytes,
    required Size imageSize,
    required Size recognizedSize,
    required Future<OcrResult> Function({
      required Uint8List rotatedBytes,
      required Size rotatedOriginalSize,
      required Size rotatedRecognizedSize,
      required int degrees,
      required Stopwatch timer,
    })
    recognizeCandidate,
    required Stopwatch timer,
  }) async {
    final rotated = await OcrPreprocessor.rotate(ocrBytes, degrees);
    return recognizeCandidate(
      rotatedBytes: rotated,
      rotatedOriginalSize: degrees == 180
          ? imageSize
          : Size(imageSize.height, imageSize.width),
      rotatedRecognizedSize: degrees == 180
          ? recognizedSize
          : Size(recognizedSize.height, recognizedSize.width),
      degrees: degrees,
      timer: timer,
    );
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
