import 'dart:math' as math;
import 'dart:ui';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/ocr/orientation_geometry_models.dart';

/// Pengurut blok OCR menggunakan XY-Cut rekursif, deteksi kolom/tabel, dan row-band.
///
/// Alur Urutan Baca Berbasis Orientasi:
/// 1. [OrientationAwareReadingOrder] mengurutkan baris di dalam tiap blok.
/// 2. [OrientationGeometryUtils] menyediakan proyeksi [BlockGeometry] dan [ColumnGeometry].
/// 3. [OrientationBlockSorter] *(di sini)* mengurutkan urutan baca antar-blok untuk layout multi-kolom, grid, dan struk.
class OrientationBlockSorter {
  const OrientationBlockSorter._();

  static final RegExp _numericOrCurrencyRegex = RegExp(
    r'^(?:(?:rp|idr|usd|eur|sgd|myr|rm|\$|\u20AC|\u00A3|\u00A5|â‚¬|Â£|Â¥)\.?\s*)?[-+]?\d[\d.,/\s:%xX]*(?:%|x|X|k|K)?$',
    caseSensitive: false,
  );

  /// Mengurutkan blok secara rekursif dengan algoritma XY-Cut pada koordinat dokumen.
  static List<BlockGeometry> orderBlocksRecursiveXY(
    List<BlockGeometry> items, {
    int depth = 0,
  }) {
    if (items.length <= 1) return items;
    if (depth >= 12) return _orderBlockItemsByBands(items);

    final medianLineHeight = OrientationGeometryUtils.medianLineCrossExtent(
      items,
    );
    final horizontalGapThreshold = math.max(6.0, medianLineHeight * 0.75);

    final horizontalBands = _splitAlongCrossAxis(
      items,
      minGap: horizontalGapThreshold,
    );
    final verticalColumns = _splitAlongReadAxis(
      items,
      medianLineHeight: medianLineHeight,
    );

    final hasHorizontalSplit = horizontalBands.length >= 2;
    final hasVerticalSplit = verticalColumns.length >= 2;

    if (hasHorizontalSplit && hasVerticalSplit) {
      final horizontalHasMultiItemRow = horizontalBands.any(
        (band) =>
            _splitAlongReadAxis(
              band,
              medianLineHeight: medianLineHeight,
            ).length >=
            2,
      );
      final verticalIsTrueMultiColumn =
          _isTrueMultiColumnSplit(verticalColumns) &&
          !_isTabularNumericColumns(verticalColumns);

      final chosenGroups =
          (horizontalHasMultiItemRow || !verticalIsTrueMultiColumn)
          ? horizontalBands
          : verticalColumns;
      return [
        for (final group in chosenGroups)
          ...orderBlocksRecursiveXY(group, depth: depth + 1),
      ];
    }

    if (hasHorizontalSplit) {
      return [
        for (final band in horizontalBands)
          ...orderBlocksRecursiveXY(band, depth: depth + 1),
      ];
    }

    if (hasVerticalSplit) {
      if (_isTabularNumericColumns(verticalColumns)) {
        return _orderBlockItemsByBands(items);
      }
      return [
        for (final column in verticalColumns)
          ...orderBlocksRecursiveXY(column, depth: depth + 1),
      ];
    }

    return _orderBlockItemsByBands(items);
  }

  /// Pembanding antar-blok saat orientasi campuran tidak memakai XY-Cut penuh.
  static int compareBlocks(
    OcrBlockData a,
    OcrBlockData b,
    TextOrientation documentOrientation,
    Offset documentAxis,
    Offset documentCross,
  ) {
    final aOrientation = OrientationGeometryUtils.blockOrientation(
      a,
      documentOrientation,
    );
    final bOrientation = OrientationGeometryUtils.blockOrientation(
      b,
      documentOrientation,
    );
    if (aOrientation == documentOrientation &&
        bOrientation == documentOrientation) {
      final aGeometry = BlockGeometry.from(a, documentAxis, documentCross);
      final bGeometry = BlockGeometry.from(b, documentAxis, documentCross);
      final cross = aGeometry.crossMin.compareTo(bGeometry.crossMin);
      if (cross != 0) return cross;
      final read = aGeometry.readMin.compareTo(bGeometry.readMin);
      if (read != 0) return read;
    }

    final top = a.boundingBox.top.compareTo(b.boundingBox.top);
    if (top != 0) return top;
    final left = a.boundingBox.left.compareTo(b.boundingBox.left);
    if (left != 0) return left;

    final aPriority = aOrientation == documentOrientation ? 0 : 1;
    final bPriority = bOrientation == documentOrientation ? 0 : 1;
    return aPriority.compareTo(bPriority);
  }

  static List<List<BlockGeometry>> _splitAlongCrossAxis(
    List<BlockGeometry> items, {
    required double minGap,
  }) {
    final sorted = [...items]
      ..sort((a, b) {
        final cross = a.crossMin.compareTo(b.crossMin);
        return cross != 0 ? cross : a.readMin.compareTo(b.readMin);
      });

    final bands = <List<BlockGeometry>>[];
    var currentBand = <BlockGeometry>[sorted.first];
    var currentCrossMax = sorted.first.crossMax;

    for (final item in sorted.skip(1)) {
      if (item.crossMin - currentCrossMax >= minGap) {
        bands.add(currentBand);
        currentBand = [item];
        currentCrossMax = item.crossMax;
      } else {
        currentBand.add(item);
        if (item.crossMax > currentCrossMax) {
          currentCrossMax = item.crossMax;
        }
      }
    }
    bands.add(currentBand);
    return bands;
  }

  static List<List<BlockGeometry>> _splitAlongReadAxis(
    List<BlockGeometry> items, {
    required double medianLineHeight,
  }) {
    final sorted = [...items]
      ..sort((a, b) {
        final read = a.readMin.compareTo(b.readMin);
        return read != 0 ? read : a.crossMin.compareTo(b.crossMin);
      });

    final columns = <List<BlockGeometry>>[];
    var currentColumn = <BlockGeometry>[sorted.first];
    var currentReadMin = sorted.first.readMin;
    var currentReadMax = sorted.first.readMax;

    for (final item in sorted.skip(1)) {
      final gap = item.readMin - currentReadMax;
      final smallerWidth = math.min(
        currentReadMax - currentReadMin,
        item.readWidth,
      );
      final minGap = math.max(
        2.0,
        math.min(smallerWidth * 0.08, medianLineHeight * 0.45),
      );
      if (gap >= minGap) {
        columns.add(currentColumn);
        currentColumn = [item];
        currentReadMin = item.readMin;
        currentReadMax = item.readMax;
      } else {
        currentColumn.add(item);
        if (item.readMax > currentReadMax) {
          currentReadMax = item.readMax;
        }
      }
    }
    columns.add(currentColumn);
    return columns;
  }

  static bool _isTrueMultiColumnSplit(List<List<BlockGeometry>> columns) {
    if (columns.length < 2) return false;
    final geometries = [for (final col in columns) ColumnGeometry(col)];
    var repeatedColumn = false;

    for (var i = 0; i < geometries.length; i++) {
      final col = geometries[i];
      final lineCount = col.items.fold<int>(
        0,
        (sum, item) => sum + item.block.lines.length,
      );
      if (lineCount >= 2) repeatedColumn = true;
      if (i == 0) continue;

      final prev = geometries[i - 1];
      final gap = col.readMin - prev.readMax;
      final smallerWidth = math.min(col.readWidth, prev.readWidth);
      final overlap =
          math.min(col.crossMax, prev.crossMax) -
          math.max(col.crossMin, prev.crossMin);
      final smallerHeight = math.min(col.crossHeight, prev.crossHeight);
      if (smallerWidth <= 0 ||
          smallerHeight <= 0 ||
          gap < smallerWidth * 0.1 ||
          overlap < smallerHeight * 0.25) {
        return false;
      }
    }
    return repeatedColumn;
  }

  static bool _isTabularNumericColumns(List<List<BlockGeometry>> columns) {
    if (columns.length < 2) return false;

    var hasNumericColumn = false;
    for (final col in columns) {
      if (col.isEmpty) continue;
      if (col.any((item) => item.block.lines.length != 1)) return false;
      final allNumeric = col.every((item) {
        final text = item.block.lines.single.text.trim();
        return text.isNotEmpty && _numericOrCurrencyRegex.hasMatch(text);
      });
      if (allNumeric) hasNumericColumn = true;
    }
    return hasNumericColumn;
  }

  static List<BlockGeometry> _orderBlockItemsByBands(
    List<BlockGeometry> items,
  ) {
    if (items.length <= 1) return items;

    final sorted = [...items]
      ..sort((a, b) {
        final cross = a.crossCenter.compareTo(b.crossCenter);
        return cross != 0 ? cross : a.readMin.compareTo(b.readMin);
      });

    final medianLineHeight = OrientationGeometryUtils.medianLineCrossExtent(
      sorted,
    );
    final bandThreshold = math.max(6.0, medianLineHeight * 0.5);
    final bands = <List<BlockGeometry>>[];

    for (final item in sorted) {
      if (bands.isEmpty ||
          _stacksVerticallyWithBand(bands.last, item) ||
          !_belongsToSameRowBand(bands.last, item, bandThreshold)) {
        bands.add([item]);
      } else {
        bands.last.add(item);
      }
    }

    final result = <BlockGeometry>[];
    for (final band in bands) {
      band.sort((a, b) {
        final read = a.readMin.compareTo(b.readMin);
        return read != 0 ? read : a.crossMin.compareTo(b.crossMin);
      });
      result.addAll(band);
    }
    return result;
  }

  static bool _stacksVerticallyWithBand(
    List<BlockGeometry> band,
    BlockGeometry item,
  ) {
    return band.any((existing) {
      final readOverlap =
          math.min(existing.readMax, item.readMax) -
          math.max(existing.readMin, item.readMin);
      final smallerWidth = math.min(existing.readWidth, item.readWidth);
      return smallerWidth > 0 && readOverlap >= smallerWidth * 0.35;
    });
  }

  static bool _belongsToSameRowBand(
    List<BlockGeometry> band,
    BlockGeometry item,
    double bandThreshold,
  ) {
    final bandCrossMin = band.map((e) => e.crossMin).reduce(math.min);
    final bandCrossMax = band.map((e) => e.crossMax).reduce(math.max);
    final verticalOverlap =
        math.min(bandCrossMax, item.crossMax) -
        math.max(bandCrossMin, item.crossMin);
    final minItemHeight = math.min(
      band.map((e) => e.crossHeight).reduce(math.min),
      item.crossHeight,
    );
    final substantialOverlap =
        minItemHeight > 0 && verticalOverlap >= minItemHeight * 0.5;
    final centerDiff = (item.crossCenter - band.first.crossCenter).abs();
    return substantialOverlap || centerDiff <= bandThreshold;
  }
}
