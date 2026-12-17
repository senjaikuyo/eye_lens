import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/services/ocr/vertical_text_detector.dart';

/// Detektor kandidat strip teks vertikal bertumpuk (seperti papan `D/O/R/O/N/G`).
///
/// Alur Pemulihan Teks Vertikal Bertumpuk:
/// 1. [OcrService] memanggil [StackedVerticalOcrHelper] saat pass 1 mengindikasikan strip vertikal gagal/pecah.
/// 2. [StackedVerticalDetector] *(di sini)* memilih kandidat strip dari region detektor, fragmen pass 1, atau fallback seluruh citra.
/// 3. [StackedVerticalSegmenter] memotong strip menjadi kotak huruf dan merangkainya ke kanvas horizontal.
/// 4. [StackedVerticalMerger] memetakan hasil OCR kanvas kembali ke posisi vertikal asli.
class StackedVerticalDetector {
  const StackedVerticalDetector._();

  static final RegExp _shortAlphaFragmentRegex = RegExp(r'^[A-Za-z]{1,4}$');

  /// Mengecek apakah seluruh hasil pass 1 merupakan pecahan pendek (1–4 huruf
  /// alfabet murni) yang kemungkinan berasal dari satu papan vertikal bertumpuk.
  static bool looksLikeFragmentedVerticalColumn(List<OcrLineData> pass1Lines) {
    if (pass1Lines.length < 2 || pass1Lines.length > 8) return false;

    var hasMultiCharFragment = false;
    var tallOrSquareCount = 0;

    for (final line in pass1Lines) {
      final trimmed = line.text.trim();
      if (!_shortAlphaFragmentRegex.hasMatch(trimmed)) return false;
      if (trimmed.length >= 2) hasMultiCharFragment = true;
      final box = line.boundingBox;
      if (box.width > 0 && box.height / box.width >= 0.85) {
        tallOrSquareCount++;
      }
    }

    if (!hasMultiCharFragment) return false;
    return tallOrSquareCount * 2 >= pass1Lines.length;
  }

  /// Memilih kandidat strip vertikal dari daftar region detektor dan hasil pass 1.
  static List<Rect> selectCandidateStrips({
    required List<Rect> detectedRegions,
    required List<OcrLineData> pass1Lines,
    required Size imageSize,
  }) {
    if (imageSize.width <= 0 || imageSize.height <= 0) return const [];

    final existingVerticalLines = <OcrLineData>{
      for (final col in VerticalTextDetector.characterColumns(pass1Lines))
        ...col,
    };

    final candidates = <Rect>[];
    _collectTallDetectedRegions(
      detectedRegions: detectedRegions,
      pass1Lines: pass1Lines,
      existingVerticalLines: existingVerticalLines,
      imageSize: imageSize,
      candidates: candidates,
    );
    _collectGroupedMissedRegions(
      detectedRegions: detectedRegions,
      pass1Lines: pass1Lines,
      imageSize: imageSize,
      candidates: candidates,
    );
    if (candidates.isEmpty && looksLikeFragmentedVerticalColumn(pass1Lines)) {
      _collectFragmentedPass1Strips(
        pass1Lines: pass1Lines,
        imageSize: imageSize,
        candidates: candidates,
      );
    }
    if (candidates.isEmpty) return const [];

    final deduplicated = _deduplicateOverlapping(candidates)
      ..sort((a, b) => (b.width * b.height).compareTo(a.width * a.height));
    return deduplicated
        .take(StackedVerticalOcrHelper.maxCandidateStrips)
        .toList(growable: false);
  }

  /// Pencarian fallback di seluruh citra bila pass 1 kosong dan detektor tidak
  /// mengembalikan kandidat strip vertikal sama sekali.
  static List<Rect> findWholeImageVerticalStrips({
    required Uint8List rgba,
    required int width,
    required int height,
  }) {
    if (width < 24 || height < 48 || rgba.length < width * height * 4) {
      return const [];
    }

    final step = math.max(1, math.min(width, height) ~/ 240);
    final sw = width ~/ step;
    final sh = height ~/ step;
    if (sw < 16 || sh < 24) return const [];

    final gray = _downsampleGrayscale(rgba, width, sw, sh, step);
    final colEdgeEnergy = _columnVerticalEdgeEnergy(gray, sw, sh);
    final maxEnergy = colEdgeEnergy.reduce(math.max);
    if (maxEnergy < 4.0) return const [];

    final threshold = math.max(4.0, maxEnergy * 0.35);
    final mergedRuns = _extractMergedEdgeRuns(colEdgeEnergy, sw, threshold);

    final candidates = <Rect>[];
    for (final run in mergedRuns) {
      final runW = (run.$2 - run.$1 + 1) * step;
      if (runW < 12 || runW > width * 0.65) continue;
      final pad = math.max(12, (runW * 0.30).round());
      final left = math.max(0, run.$1 * step - pad).toDouble();
      final right = math.min(width, (run.$2 + 1) * step + pad).toDouble();
      final rect = Rect.fromLTRB(left, 0, right, height.toDouble());
      if (rect.height / math.max(1.0, rect.width) >=
          StackedVerticalOcrHelper.verticalAspectThreshold) {
        candidates.add(rect);
      }
    }

    candidates.sort(
      (a, b) => (b.width * b.height).compareTo(a.width * a.height),
    );
    return candidates.take(2).toList(growable: false);
  }

  static void _collectTallDetectedRegions({
    required List<Rect> detectedRegions,
    required List<OcrLineData> pass1Lines,
    required Set<OcrLineData> existingVerticalLines,
    required Size imageSize,
    required List<Rect> candidates,
  }) {
    for (final rawRegion in detectedRegions) {
      final region = _clampRect(rawRegion, imageSize);
      if (region.width < 10 || region.height < 24) continue;
      if (region.height / region.width <
          StackedVerticalOcrHelper.verticalAspectThreshold) {
        continue;
      }
      if (_isWellRecognizedInPass1(
        region: region,
        pass1Lines: pass1Lines,
        existingVerticalLines: existingVerticalLines,
      )) {
        continue;
      }
      candidates.add(region);
    }
  }

  static void _collectGroupedMissedRegions({
    required List<Rect> detectedRegions,
    required List<OcrLineData> pass1Lines,
    required Size imageSize,
    required List<Rect> candidates,
  }) {
    final missedRegions = <Rect>[];
    for (final rawRegion in detectedRegions) {
      final region = _clampRect(rawRegion, imageSize);
      if (region.width < 6 || region.height < 8) continue;
      final alreadyCovered = candidates.any(
        (c) => c.inflate(4).contains(region.center),
      );
      if (alreadyCovered) continue;
      if (_linesInsideRegion(region, pass1Lines).isEmpty) {
        missedRegions.add(region);
      }
    }
    if (missedRegions.length < 2) return;

    for (final merged in _groupVerticallyAlignedRegions(missedRegions)) {
      if (merged.height / math.max(1.0, merged.width) >=
          StackedVerticalOcrHelper.verticalAspectThreshold) {
        candidates.add(merged);
      }
    }
  }

  static void _collectFragmentedPass1Strips({
    required List<OcrLineData> pass1Lines,
    required Size imageSize,
    required List<Rect> candidates,
  }) {
    final fragmentRects = [
      for (final line in pass1Lines) _clampRect(line.boundingBox, imageSize),
    ].where((r) => r.width >= 6 && r.height >= 8).toList();
    if (fragmentRects.length < 2) return;

    for (final merged in _groupVerticallyAlignedRegions(fragmentRects)) {
      if (merged.height / math.max(1.0, merged.width) <
          StackedVerticalOcrHelper.verticalAspectThreshold) {
        continue;
      }
      final padY = merged.height * 0.04;
      candidates.add(
        _clampRect(
          Rect.fromLTRB(
            merged.left,
            merged.top - padY,
            merged.right,
            merged.bottom + padY,
          ),
          imageSize,
        ),
      );
    }
  }

  static Uint8List _downsampleGrayscale(
    Uint8List rgba,
    int width,
    int sw,
    int sh,
    int step,
  ) {
    final gray = Uint8List(sw * sh);
    for (var y = 0; y < sh; y++) {
      final sy = y * step;
      for (var x = 0; x < sw; x++) {
        final idx = (sy * width + x * step) * 4;
        final lum =
            (0.299 * rgba[idx] + 0.587 * rgba[idx + 1] + 0.114 * rgba[idx + 2])
                .round();
        gray[y * sw + x] = lum.clamp(0, 255);
      }
    }
    return gray;
  }

  static Float64List _columnVerticalEdgeEnergy(
    Uint8List gray,
    int sw,
    int sh,
  ) {
    final energy = Float64List(sw);
    for (var x = 0; x < sw; x++) {
      var strongEdges = 0.0;
      for (var y = 1; y < sh; y++) {
        if ((gray[y * sw + x] - gray[(y - 1) * sw + x]).abs() >= 35) {
          strongEdges += 1.0;
        }
      }
      energy[x] = strongEdges;
    }
    return energy;
  }

  static List<(int, int)> _extractMergedEdgeRuns(
    Float64List colEdgeEnergy,
    int sw,
    double threshold,
  ) {
    final runs = <(int, int)>[];
    var runStart = -1;
    for (var x = 0; x < sw; x++) {
      if (colEdgeEnergy[x] >= threshold) {
        if (runStart < 0) runStart = x;
      } else if (runStart >= 0) {
        runs.add((runStart, x - 1));
        runStart = -1;
      }
    }
    if (runStart >= 0) runs.add((runStart, sw - 1));

    final mergedRuns = <(int, int)>[];
    final maxGapCols = math.max(2, (sw * 0.04).round());
    for (final run in runs) {
      if (mergedRuns.isEmpty || run.$1 - mergedRuns.last.$2 > maxGapCols) {
        mergedRuns.add(run);
      } else {
        mergedRuns[mergedRuns.length - 1] = (mergedRuns.last.$1, run.$2);
      }
    }
    return mergedRuns;
  }

  static bool _isWellRecognizedInPass1({
    required Rect region,
    required List<OcrLineData> pass1Lines,
    required Set<OcrLineData> existingVerticalLines,
  }) {
    final inside = _linesInsideRegion(region, pass1Lines);
    if (inside.isEmpty) return false;

    final verticalHits = inside
        .where((l) => existingVerticalLines.contains(l))
        .length;
    if (verticalHits >= 2 && verticalHits == inside.length) return true;

    final avgConf = _averageConfidence(inside.map((l) => l.confidence));
    final charCount = inside
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    return avgConf >= 0.78 && charCount >= 2;
  }

  static List<OcrLineData> _linesInsideRegion(
    Rect region,
    List<OcrLineData> lines,
  ) {
    final inflated = region.inflate(4);
    return lines
        .where((line) => inflated.contains(line.boundingBox.center))
        .toList(growable: false);
  }

  static List<Rect> _groupVerticallyAlignedRegions(List<Rect> regions) {
    final sorted = [...regions]
      ..sort((a, b) => a.center.dx.compareTo(b.center.dx));
    final used = List<bool>.filled(sorted.length, false);
    final groups = <Rect>[];

    for (var i = 0; i < sorted.length; i++) {
      if (used[i]) continue;
      final anchor = sorted[i];
      final members = <Rect>[anchor];
      used[i] = true;
      final maxDx = math.max(anchor.width, anchor.height) * 0.75;
      for (var j = i + 1; j < sorted.length; j++) {
        if (used[j]) continue;
        final candidate = sorted[j];
        if ((candidate.center.dx - anchor.center.dx).abs() <= maxDx) {
          members.add(candidate);
          used[j] = true;
        }
      }
      if (members.length >= 2) {
        groups.add(members.reduce((a, b) => a.expandToInclude(b)));
      }
    }
    return groups;
  }

  static List<Rect> _deduplicateOverlapping(List<Rect> rects) {
    final result = <Rect>[];
    for (final rect in rects) {
      var merged = false;
      for (var i = 0; i < result.length; i++) {
        final inter = result[i].intersect(rect);
        if (inter.width <= 0 || inter.height <= 0) continue;
        final minArea = math.min(
          result[i].width * result[i].height,
          rect.width * rect.height,
        );
        final minW = math.min(result[i].width, rect.width);
        final sameCol = minW > 0 && (inter.width / minW) >= 0.5;
        final areaOverlap =
            minArea > 0 && (inter.width * inter.height) / minArea >= 0.5;
        if (areaOverlap || sameCol) {
          result[i] = result[i].expandToInclude(rect);
          merged = true;
          break;
        }
      }
      if (!merged) result.add(rect);
    }
    return result;
  }

  static Rect _clampRect(Rect rect, Size bounds) {
    final left = rect.left.clamp(0.0, bounds.width);
    final top = rect.top.clamp(0.0, bounds.height);
    final right = rect.right.clamp(left, bounds.width);
    final bottom = rect.bottom.clamp(top, bounds.height);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  static double _averageConfidence(Iterable<double?> confidences) {
    var sum = 0.0;
    var count = 0;
    for (final c in confidences) {
      if (c != null && c.isFinite) {
        sum += c;
        count++;
      }
    }
    return count == 0 ? 0.0 : sum / count;
  }
}
