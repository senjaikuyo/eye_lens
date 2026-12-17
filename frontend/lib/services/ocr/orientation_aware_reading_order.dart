import 'dart:math' as math;

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/ocr/orientation_block_sorter.dart';
import 'package:eye_lens/services/ocr/orientation_geometry_models.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';

/// Menyusun urutan baca memakai arah baseline dan orientasi teks.
///
/// Alur Urutan Baca Berbasis Orientasi:
/// 1. [TextFormatter] memanggil [OrientationAwareReadingOrder.resolve] untuk mengurutkan blok OCR.
/// 2. [OrientationAwareReadingOrder] *(di sini)* mengurutkan baris di dalam setiap blok dan mendelegasikan pengurutan antar-blok ke [OrientationBlockSorter].
/// 3. [OrientationGeometryUtils] menyediakan proyeksi geometri berbasis [TextOrientationAnalyzer].
class OrientationAwareReadingOrder {
  const OrientationAwareReadingOrder._();

  /// Mengurutkan blok dan baris di dalamnya mengikuti arah baca dominan dokumen.
  static List<OcrBlockData> resolve(List<OcrBlockData> blocks) {
    final valid = blocks.where((b) => b.lines.isNotEmpty).toList();
    if (valid.isEmpty) return List.unmodifiable(<OcrBlockData>[]);

    final allLines = valid.expand((b) => b.lines).toList();
    final documentOrientation = TextOrientationAnalyzer.analyze(
      allLines,
    ).dominantOrientation;
    final documentAxis = readingAxisFor(documentOrientation);
    final documentCross = crossAxisFor(documentAxis);

    final ordered = [
      for (final block in valid)
        _orderBlock(block, fallbackOrientation: documentOrientation),
    ];

    final columnsAllowed = valid.every(
      (block) =>
          OrientationGeometryUtils.blockOrientation(
            block,
            documentOrientation,
          ) ==
          documentOrientation,
    );
    if (columnsAllowed && ordered.length >= 2) {
      final items = [
        for (final block in ordered)
          BlockGeometry.from(block, documentAxis, documentCross),
      ];
      final xyOrdered = OrientationBlockSorter.orderBlocksRecursiveXY(items);
      return List.unmodifiable(xyOrdered.map((item) => item.block));
    }

    ordered.sort(
      (a, b) => OrientationBlockSorter.compareBlocks(
        a,
        b,
        documentOrientation,
        documentAxis,
        documentCross,
      ),
    );
    return List.unmodifiable(ordered);
  }

  static OcrBlockData _orderBlock(
    OcrBlockData block, {
    required TextOrientation fallbackOrientation,
  }) {
    final geoms = [for (final line in block.lines) LineGeometry.from(line)];
    if (geoms.length < 2) {
      return OcrBlockData(
        text: block.text,
        boundingBox: block.boundingBox,
        lines: List.unmodifiable(block.lines),
      );
    }

    final blockOrientation = OrientationGeometryUtils.dominantOrientation(
      geoms,
      fallback: fallbackOrientation,
    );
    final blockAxis = readingAxisFor(blockOrientation);
    final blockExtent = OrientationGeometryUtils.extent(
      block.boundingBox,
      blockAxis,
    );

    final split = _detectColumnSplit(geoms, blockExtent);
    final orderedLines = _orderSplitColumns(geoms, split);
    if (orderedLines.isEmpty) {
      orderedLines.addAll(_orderByBands(geoms));
    }

    return OcrBlockData(
      text: block.text,
      boundingBox: block.boundingBox,
      lines: List.unmodifiable(orderedLines),
    );
  }

  static List<OcrLineData> _orderSplitColumns(
    List<LineGeometry> geoms,
    double? split,
  ) {
    if (split == null) return <OcrLineData>[];
    final left = <LineGeometry>[];
    final right = <LineGeometry>[];
    for (final geom in geoms) {
      (geom.readPosition < split ? left : right).add(geom);
    }
    if (left.length < 2 || right.length < 2) return <OcrLineData>[];
    left.sort(_compareWithinBand);
    right.sort(_compareWithinBand);
    return [
      ...left.map((g) => g.line),
      ...right.map((g) => g.line),
    ];
  }

  static List<OcrLineData> _orderByBands(List<LineGeometry> geoms) {
    final sorted = [...geoms]
      ..sort((a, b) {
        final cross = a.crossPosition.compareTo(b.crossPosition);
        return cross != 0 ? cross : a.readPosition.compareTo(b.readPosition);
      });

    final crossSizes =
        sorted
            .map((g) => g.crossExtent)
            .where((v) => v.isFinite && v > 0)
            .toList()
          ..sort();
    final medianCross = crossSizes.isEmpty
        ? 12.0
        : crossSizes.length.isOdd
        ? crossSizes[crossSizes.length ~/ 2]
        : (crossSizes[crossSizes.length ~/ 2 - 1] +
                  crossSizes[crossSizes.length ~/ 2]) /
              2;
    final threshold = math.max(8.0, medianCross * 0.8);

    final bands = <List<LineGeometry>>[];
    for (final geom in sorted) {
      final stacksVertically =
          bands.isNotEmpty && _stacksVerticallyInBand(bands.last, geom);
      if (bands.isEmpty ||
          stacksVertically ||
          geom.crossPosition - bands.last.first.crossPosition > threshold) {
        bands.add([geom]);
      } else {
        bands.last.add(geom);
      }
    }

    final result = <OcrLineData>[];
    for (final band in bands) {
      band.sort(_compareWithinBand);
      result.addAll(band.map((g) => g.line));
    }
    return result;
  }

  static bool _stacksVerticallyInBand(
    List<LineGeometry> band,
    LineGeometry geom,
  ) {
    return band.any((existing) {
      final aMin = existing.readPosition - existing.readExtent / 2;
      final aMax = existing.readPosition + existing.readExtent / 2;
      final bMin = geom.readPosition - geom.readExtent / 2;
      final bMax = geom.readPosition + geom.readExtent / 2;
      final overlap = math.min(aMax, bMax) - math.max(aMin, bMin);
      final smallerWidth = math.min(existing.readExtent, geom.readExtent);
      return smallerWidth > 0 && overlap >= smallerWidth * 0.35;
    });
  }

  static int _compareWithinBand(LineGeometry a, LineGeometry b) {
    final along = a.readPosition.compareTo(b.readPosition);
    if (along != 0) return along;
    final cross = a.crossPosition.compareTo(b.crossPosition);
    return cross != 0
        ? cross
        : a.line.boundingBox.top.compareTo(b.line.boundingBox.top);
  }

  /// Deteksi dua kolom di dalam satu blok memakai proyeksi sumbu baca.
  static double? _detectColumnSplit(
    List<LineGeometry> geoms,
    double blockExtent,
  ) {
    if (geoms.length < 4 || blockExtent <= 0) return null;
    if (geoms.any((g) => g.readExtent > blockExtent * 0.6)) return null;

    final byRead = [...geoms]
      ..sort((a, b) => a.readPosition.compareTo(b.readPosition));
    final minimumGap = math.max(20.0, blockExtent * 0.06);
    double? bestSplit;
    var bestGap = 0.0;

    for (var cut = 2; cut <= byRead.length - 2; cut++) {
      final left = byRead.sublist(0, cut);
      final right = byRead.sublist(cut);
      final maxLeftRight = left
          .map((g) => g.readPosition + g.readExtent / 2)
          .reduce(math.max);
      final minRightLeft = right
          .map((g) => g.readPosition - g.readExtent / 2)
          .reduce(math.min);
      final gap = minRightLeft - maxLeftRight;
      if (gap >= minimumGap && gap > bestGap) {
        bestGap = gap;
        bestSplit = (maxLeftRight + minRightLeft) / 2;
      }
    }
    return bestSplit;
  }
}
