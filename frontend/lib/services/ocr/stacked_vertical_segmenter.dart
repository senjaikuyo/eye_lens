import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:eye_lens/services/ocr/stacked_vertical_ocr_helper.dart';

/// Segmenter piksel untuk memecah satu strip vertikal menjadi kotak huruf tegak.
///
/// Alur Pemulihan Teks Vertikal Bertumpuk:
/// 1. [StackedVerticalDetector] menemukan kandidat strip vertikal pada citra.
/// 2. [StackedVerticalSegmenter] *(di sini)* melakukan binarisasi Otsu, pembersihan bingkai tepi via connected components, dan proyeksi horizontal untuk menghasilkan [StackedVerticalStripSegmentation].
/// 3. [StackedVerticalOcrHelper] menyusun potongan huruf ke [HorizontalStripCanvas] dan [StackedVerticalMerger] memetakan hasil OCR kembali ke posisi vertikal asli.
class StackedVerticalSegmenter {
  const StackedVerticalSegmenter._();

  /// Memisahkan satu strip vertikal menjadi daftar kotak huruf tegak (atas -> bawah).
  static StackedVerticalStripSegmentation? segmentVerticalStrip({
    required Uint8List rgba,
    required int imageWidth,
    required int imageHeight,
    required Rect stripRect,
  }) {
    if (imageWidth <= 0 ||
        imageHeight <= 0 ||
        rgba.length < imageWidth * imageHeight * 4) {
      return null;
    }

    final left = stripRect.left.floor().clamp(0, imageWidth - 1);
    final top = stripRect.top.floor().clamp(0, imageHeight - 1);
    final right = stripRect.right.ceil().clamp(left + 1, imageWidth);
    final bottom = stripRect.bottom.ceil().clamp(top + 1, imageHeight);
    final w = right - left;
    final h = bottom - top;
    if (w < 8 || h < 20) return null;

    final binarized = _binarizeStrip(
      rgba: rgba,
      imageWidth: imageWidth,
      left: left,
      top: top,
      w: w,
      h: h,
    );
    if (binarized == null) return null;

    final (mask, bgColor) = binarized;
    _removeTallBorderComponents(mask: mask, width: w, height: h);

    final mergedRuns = _extractVerticalInkRuns(mask, w, h);
    if (mergedRuns.isEmpty) return null;

    final glyphRects = _buildGlyphRects(
      mask: mask,
      runs: mergedRuns,
      left: left,
      top: top,
      w: w,
    );
    if (glyphRects.length < 2) return null;

    final aspectRatios =
        glyphRects.map((r) => r.height / math.max(1.0, r.width)).toList()
          ..sort();
    final medianAspect = aspectRatios[aspectRatios.length ~/ 2];
    if (medianAspect < 0.35 || medianAspect > 4.0) return null;

    return StackedVerticalStripSegmentation(
      stripRect: Rect.fromLTRB(
        left.toDouble(),
        top.toDouble(),
        right.toDouble(),
        bottom.toDouble(),
      ),
      glyphRects: List.unmodifiable(glyphRects),
      backgroundColor: bgColor,
    );
  }

  static (Uint8List, ui.Color)? _binarizeStrip({
    required Uint8List rgba,
    required int imageWidth,
    required int left,
    required int top,
    required int w,
    required int h,
  }) {
    final gray = Uint8List(w * h);
    final histogram = Int32List(256);
    for (var y = 0; y < h; y++) {
      final srcRow = (top + y) * imageWidth + left;
      final dstRow = y * w;
      for (var x = 0; x < w; x++) {
        final p = (srcRow + x) * 4;
        final lum =
            (0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2])
                .round()
                .clamp(0, 255);
        gray[dstRow + x] = lum;
        histogram[lum]++;
      }
    }

    final otsu = _otsuThreshold(histogram, w * h);
    var darkCount = 0;
    var lightCount = 0;
    var darkSum = 0.0;
    var lightSum = 0.0;
    for (var i = 0; i < gray.length; i++) {
      final v = gray[i];
      if (v <= otsu) {
        darkCount++;
        darkSum += v;
      } else {
        lightCount++;
        lightSum += v;
      }
    }
    if (darkCount == 0 || lightCount == 0) return null;
    if ((lightSum / lightCount - darkSum / darkCount).abs() < 28.0) {
      return null;
    }

    final fgIsDark = darkCount <= lightCount;
    var bgR = 0.0;
    var bgG = 0.0;
    var bgB = 0.0;
    var bgCount = 0;
    final mask = Uint8List(w * h);

    for (var y = 0; y < h; y++) {
      final srcRow = (top + y) * imageWidth + left;
      final dstRow = y * w;
      for (var x = 0; x < w; x++) {
        final v = gray[dstRow + x];
        if (fgIsDark ? v <= otsu : v > otsu) {
          mask[dstRow + x] = 1;
        } else {
          final p = (srcRow + x) * 4;
          bgR += rgba[p];
          bgG += rgba[p + 1];
          bgB += rgba[p + 2];
          bgCount++;
        }
      }
    }

    final bgColor = bgCount > 0
        ? ui.Color.fromARGB(
            255,
            (bgR / bgCount).round().clamp(0, 255),
            (bgG / bgCount).round().clamp(0, 255),
            (bgB / bgCount).round().clamp(0, 255),
          )
        : (fgIsDark ? const ui.Color(0xFFFFFFFF) : const ui.Color(0xFF000000));
    return (mask, bgColor);
  }

  static List<(int, int)> _extractVerticalInkRuns(
    Uint8List mask,
    int w,
    int h,
  ) {
    final rowDensity = Float64List(h);
    var maxRowDensity = 0.0;
    for (var y = 0; y < h; y++) {
      var fgInRow = 0;
      final rowOff = y * w;
      for (var x = 0; x < w; x++) {
        if (mask[rowOff + x] == 1) fgInRow++;
      }
      final d = fgInRow / w;
      rowDensity[y] = d;
      if (d > maxRowDensity) maxRowDensity = d;
    }
    if (maxRowDensity < 0.05) return const [];

    final rowInkThreshold = math.max(0.025, maxRowDensity * 0.08);
    final rawRuns = <(int, int)>[];
    var yStart = -1;
    for (var y = 0; y < h; y++) {
      final hasInk =
          rowDensity[y] >= rowInkThreshold && (rowDensity[y] * w) >= 2.0;
      if (hasInk) {
        if (yStart < 0) yStart = y;
      } else if (yStart >= 0) {
        rawRuns.add((yStart, y - 1));
        yStart = -1;
      }
    }
    if (yStart >= 0) rawRuns.add((yStart, h - 1));
    if (rawRuns.isEmpty) return const [];

    final tinyGap = math.max(1, (h * 0.005).floor());
    final mergedRuns = <(int, int)>[];
    for (final run in rawRuns) {
      if (mergedRuns.isEmpty || run.$1 - mergedRuns.last.$2 > tinyGap) {
        mergedRuns.add(run);
      } else {
        mergedRuns[mergedRuns.length - 1] = (mergedRuns.last.$1, run.$2);
      }
    }
    return mergedRuns;
  }

  static List<Rect> _buildGlyphRects({
    required Uint8List mask,
    required List<(int, int)> runs,
    required int left,
    required int top,
    required int w,
  }) {
    final minGlyphH = math.max(3, (w * 0.10).floor());
    final glyphRects = <Rect>[];
    for (final run in runs) {
      final runH = run.$2 - run.$1 + 1;
      if (runH < minGlyphH) continue;

      final xRange = _tightenHorizontalRun(
        mask: mask,
        width: w,
        yStart: run.$1,
        yEnd: run.$2,
      );
      if (xRange == null) continue;
      final glyphW = xRange.$2 - xRange.$1 + 1;
      if (glyphW < 2) continue;
      if (runH < glyphW * 0.18 && glyphW > w * 0.75) continue;

      glyphRects.add(
        Rect.fromLTRB(
          (left + xRange.$1).toDouble(),
          (top + run.$1).toDouble(),
          (left + xRange.$2 + 1).toDouble(),
          (top + run.$2 + 1).toDouble(),
        ),
      );
    }
    return glyphRects;
  }

  /// Menghapus komponen terkoneksi berupa garis bingkai/tepi vertikal menerus.
  static void _removeTallBorderComponents({
    required Uint8List mask,
    required int width,
    required int height,
  }) {
    final total = width * height;
    final visited = Uint8List(total);
    final queue = Int32List(total);
    final componentPixels = <int>[];

    for (var start = 0; start < total; start++) {
      if (mask[start] == 0 || visited[start] == 1) continue;

      componentPixels.clear();
      var head = 0;
      var tail = 0;
      queue[tail++] = start;
      visited[start] = 1;

      var minX = start % width;
      var maxX = minX;
      var minY = start ~/ width;
      var maxY = minY;

      while (head < tail) {
        final idx = queue[head++];
        componentPixels.add(idx);
        final cx = idx % width;
        final cy = idx ~/ width;
        if (cx < minX) minX = cx;
        if (cx > maxX) maxX = cx;
        if (cy < minY) minY = cy;
        if (cy > maxY) maxY = cy;

        final neighbors = [
          if (cx > 0) idx - 1,
          if (cx + 1 < width) idx + 1,
          if (cy > 0) idx - width,
          if (cy + 1 < height) idx + width,
        ];
        for (final n in neighbors) {
          if (mask[n] == 1 && visited[n] == 0) {
            visited[n] = 1;
            queue[tail++] = n;
          }
        }
      }

      final ccW = maxX - minX + 1;
      final ccH = maxY - minY + 1;
      final touchesSideEdge = minX <= 1 || maxX >= width - 2;
      final isTallSpan = ccH > height * 0.55;
      final isSideEdgeArtifact =
          touchesSideEdge &&
          ccH > height * 0.20 &&
          ccW < width * 0.35 &&
          (ccH / math.max(1, ccW)) >= 2.2;

      if (isTallSpan || isSideEdgeArtifact) {
        for (final p in componentPixels) {
          mask[p] = 0;
        }
      }
    }
  }

  static (int, int)? _tightenHorizontalRun({
    required Uint8List mask,
    required int width,
    required int yStart,
    required int yEnd,
  }) {
    final colCounts = Int32List(width);
    var totalFg = 0;
    for (var y = yStart; y <= yEnd; y++) {
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        if (mask[rowOff + x] == 1) {
          colCounts[x]++;
          totalFg++;
        }
      }
    }
    if (totalFg < 4) return null;

    final xRuns = <(int, int, int)>[];
    var xStart = -1;
    var sum = 0;
    for (var x = 0; x < width; x++) {
      if (colCounts[x] > 0) {
        if (xStart < 0) xStart = x;
        sum += colCounts[x];
      } else if (xStart >= 0) {
        xRuns.add((xStart, x - 1, sum));
        xStart = -1;
        sum = 0;
      }
    }
    if (xStart >= 0) xRuns.add((xStart, width - 1, sum));
    if (xRuns.isEmpty) return null;

    final mergeGap = math.max(2, (width * 0.08).round());
    final merged = <(int, int, int)>[];
    for (final run in xRuns) {
      if (merged.isEmpty || run.$1 - merged.last.$2 > mergeGap) {
        merged.add(run);
      } else {
        final prev = merged.last;
        merged[merged.length - 1] = (prev.$1, run.$2, prev.$3 + run.$3);
      }
    }

    merged.sort((a, b) => b.$3.compareTo(a.$3));
    final primary = merged.first;
    var minX = primary.$1;
    var maxX = primary.$2;
    for (final other in merged.skip(1)) {
      if (other.$3 >= primary.$3 * 0.25) {
        if (other.$1 < minX) minX = other.$1;
        if (other.$2 > maxX) maxX = other.$2;
      }
    }
    return (minX, maxX);
  }

  static int _otsuThreshold(Int32List histogram, int totalPixels) {
    if (totalPixels <= 0) return 128;
    var sumAll = 0.0;
    for (var i = 0; i < 256; i++) {
      sumAll += i * histogram[i];
    }

    var sumB = 0.0;
    var wB = 0;
    var maxVariance = -1.0;
    var bestThreshold = 128;

    for (var t = 0; t < 256; t++) {
      wB += histogram[t];
      if (wB == 0) continue;
      final wF = totalPixels - wB;
      if (wF == 0) break;

      sumB += t * histogram[t];
      final diff = (sumB / wB) - ((sumAll - sumB) / wF);
      final variance = wB.toDouble() * wF.toDouble() * diff * diff;
      if (variance > maxVariance) {
        maxVariance = variance;
        bestThreshold = t;
      }
    }
    return bestThreshold;
  }
}
