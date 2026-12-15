import 'dart:math' as math;
import 'dart:ui';

import 'package:eye_lens/features/ocr/orientation/text_orientation.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation_analyzer.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Menyusun urutan baca memakai arah baseline dan orientasi teks.
///
/// Koordinat atas/kiri tidak pernah dipakai sebagai penentu tunggal. Untuk
/// teks 180°, 90°, dan 270°, sumbu baca diputar mengikuti orientasi baris.
class OrientationAwareReadingOrder {
  const OrientationAwareReadingOrder._();

  static List<OcrBlockData> resolve(List<OcrBlockData> blocks) {
    final valid = blocks.where((b) => b.lines.isNotEmpty).toList();
    if (valid.isEmpty) return List.unmodifiable(<OcrBlockData>[]);

    final allLines = valid.expand((b) => b.lines).toList();
    final analysis = TextOrientationAnalyzer.analyze(allLines);
    final documentOrientation = analysis.dominantOrientation;
    final documentAxis = readingAxisFor(documentOrientation);
    final documentCross = crossAxisFor(documentAxis);

    final ordered = [
      for (final block in valid)
        _orderBlock(block, fallbackOrientation: documentOrientation),
    ];

    final columnsAllowed = valid.every(
      (block) =>
          _blockOrientation(block, documentOrientation) == documentOrientation,
    );
    if (columnsAllowed && ordered.length >= 2) {
      final items = [
        for (final block in ordered)
          _BlockGeometry.from(block, documentAxis, documentCross),
      ];
      final xyOrdered = _orderBlocksRecursiveXY(items);
      return List.unmodifiable(xyOrdered.map((item) => item.block));
    }

    ordered.sort(
      (a, b) => _compareBlocks(
        a,
        b,
        documentOrientation,
        documentAxis,
        documentCross,
      ),
    );
    return List.unmodifiable(ordered);
  }

  /// Mengurutkan blok secara rekursif dengan algoritma XY-Cut pada koordinat
  /// dokumen `(readAxis, crossAxis)`:
  /// - Untuk layout grid/stiker/poster (mis. judul di atas, lalu beberapa pita
  ///   baris berisi ikon/label kiri-ke-kanan), potongan horizontal penuh
  ///   memisahkan tiap pita baris dulu, lalu potongan vertikal di dalam tiap
  ///   pita membaca tiap sel/kolom (termasuk caption 2 baris) dari kiri ke kanan.
  /// - Untuk dokumen multi-kolom sejati (koran/artikel/sidebar), di mana tidak
  ///   ada pita baris multi-item yang terpisah penuh, potongan vertikal
  ///   membaca kolom kiri tuntas sebelum kolom kanan.
  /// - Bila tidak ada potongan bersih (mis. miring/bertumpuk), jatuh ke
  ///   pengelompokan pita baris (row-band) dengan toleransi tinggi baris.
  static List<_BlockGeometry> _orderBlocksRecursiveXY(
    List<_BlockGeometry> items, {
    int depth = 0,
  }) {
    if (items.length <= 1) return items;
    if (depth >= 12) return _orderBlockItemsByBands(items);

    final medianLineHeight = _medianLineCrossExtent(items);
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
      // Pilih potongan horizontal dulu jika ada pita baris yang benar-benar
      // memiliki beberapa kolom/elemen berdampingan (grid/stiker seperti
      // Aspire 7), ATAU jika kolom-kolom vertikal tidak saling tumpang tindih
      // secara vertikal (bukan kolom sejajar, melainkan blok terpisah atas-bawah).
      final horizontalHasMultiItemRow = horizontalBands.any(
        (band) => _splitAlongReadAxis(
          band,
          medianLineHeight: medianLineHeight,
        ).length >= 2,
      );
      final verticalIsTrueMultiColumn =
          _isTrueMultiColumnSplit(verticalColumns) &&
          !_isTabularNumericColumns(verticalColumns);

      if (horizontalHasMultiItemRow || !verticalIsTrueMultiColumn) {
        return [
          for (final band in horizontalBands)
            ..._orderBlocksRecursiveXY(band, depth: depth + 1),
        ];
      }
      return [
        for (final column in verticalColumns)
          ..._orderBlocksRecursiveXY(column, depth: depth + 1),
      ];
    }

    if (hasHorizontalSplit) {
      return [
        for (final band in horizontalBands)
          ..._orderBlocksRecursiveXY(band, depth: depth + 1),
      ];
    }

    if (hasVerticalSplit) {
      if (_isTabularNumericColumns(verticalColumns)) {
        return _orderBlockItemsByBands(items);
      }
      return [
        for (final column in verticalColumns)
          ..._orderBlocksRecursiveXY(column, depth: depth + 1),
      ];
    }

    return _orderBlockItemsByBands(items);
  }

  /// Memotong daftar blok sepanjang sumbu cross (atas ke bawah dalam koordinat
  /// dokumen) pada setiap celah penuh dengan lebar >= [minGap].
  static List<List<_BlockGeometry>> _splitAlongCrossAxis(
    List<_BlockGeometry> items, {
    required double minGap,
  }) {
    final sorted = [...items]
      ..sort((a, b) {
        final cross = a.crossMin.compareTo(b.crossMin);
        return cross != 0 ? cross : a.readMin.compareTo(b.readMin);
      });

    final bands = <List<_BlockGeometry>>[];
    var currentBand = <_BlockGeometry>[sorted.first];
    var currentCrossMax = sorted.first.crossMax;

    for (final item in sorted.skip(1)) {
      final gap = item.crossMin - currentCrossMax;
      if (gap >= minGap) {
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

  /// Memotong daftar blok sepanjang sumbu baca (kiri ke kanan dalam koordinat
  /// dokumen) pada setiap celah vertikal bersih antar kolom/sel.
  static List<List<_BlockGeometry>> _splitAlongReadAxis(
    List<_BlockGeometry> items, {
    required double medianLineHeight,
  }) {
    final sorted = [...items]
      ..sort((a, b) {
        final read = a.readMin.compareTo(b.readMin);
        return read != 0 ? read : a.crossMin.compareTo(b.crossMin);
      });

    final columns = <List<_BlockGeometry>>[];
    var currentColumn = <_BlockGeometry>[sorted.first];
    var currentReadMin = sorted.first.readMin;
    var currentReadMax = sorted.first.readMax;

    for (final item in sorted.skip(1)) {
      final gap = item.readMin - currentReadMax;
      final prevWidth = currentReadMax - currentReadMin;
      final smallerWidth = math.min(prevWidth, item.readWidth);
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

  /// Menilai apakah potongan vertikal benar-benar membentuk kolom sejajar
  /// (memiliki minimal satu kolom multi-baris dan tumpang tindih vertikal
  /// antar kolom bersebelahan), seperti artikel 2 kolom atau sidebar.
  static bool _isTrueMultiColumnSplit(List<List<_BlockGeometry>> columns) {
    if (columns.length < 2) return false;
    final geometries = [for (final col in columns) _ColumnGeometry(col)];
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

  static final RegExp _numericOrCurrencyRegex = RegExp(
    r'^(?:(?:rp|idr|usd|eur|sgd|myr|rm|\$|€|£|¥)\.?\s*)?[-+]?\d[\d.,/\s:%xX]*(?:%|x|X|k|K)?$',
    caseSensitive: false,
  );

  /// Mendeteksi layout tabular/struk (mis. kolom qty atau kolom harga di sisi
  /// kiri/kanan nama item) yang harus dibaca baris demi baris kiri-ke-kanan,
  /// bukan kolom kiri sampai habis lalu kolom kanan seperti artikel 2 kolom.
  static bool _isTabularNumericColumns(List<List<_BlockGeometry>> columns) {
    if (columns.length < 2) return false;

    var hasNumericColumn = false;
    for (final col in columns) {
      if (col.isEmpty) continue;
      if (col.any((item) => item.block.lines.length != 1)) {
        return false;
      }
      final allNumeric = col.every((item) {
        final text = item.block.lines.single.text.trim();
        return text.isNotEmpty && _numericOrCurrencyRegex.hasMatch(text);
      });
      if (allNumeric) {
        hasNumericColumn = true;
      }
    }
    return hasNumericColumn;
  }

  /// Pengurutan fallback berbasis pita baris (row-band) untuk blok-blok yang
  /// tidak memiliki potongan bersih (misal sedikit miring/tumpang tindih).
  static List<_BlockGeometry> _orderBlockItemsByBands(
    List<_BlockGeometry> items,
  ) {
    if (items.length <= 1) return items;

    final sorted = [...items]
      ..sort((a, b) {
        final cross = a.crossCenter.compareTo(b.crossCenter);
        return cross != 0 ? cross : a.readMin.compareTo(b.readMin);
      });

    final medianLineHeight = _medianLineCrossExtent(sorted);
    final bandThreshold = math.max(6.0, medianLineHeight * 0.5);

    final bands = <List<_BlockGeometry>>[];
    for (final item in sorted) {
      if (bands.isEmpty) {
        bands.add([item]);
        continue;
      }
      final lastBand = bands.last;
      // Dua blok yang tumpang tindih kuat pada sumbu baca (horizontal) pasti
      // bertumpuk atas-bawah (mis. caption 2 baris rata tengah seperti
      // "Multi Color Backlit" di atas "With 15 Color Option"), bukan
      // berdampingan kiri-kanan pada satu baris yang sama.
      final stacksVerticallyWithBand = lastBand.any((existing) {
        final readOverlap =
            math.min(existing.readMax, item.readMax) -
            math.max(existing.readMin, item.readMin);
        final smallerWidth = math.min(existing.readWidth, item.readWidth);
        return smallerWidth > 0 && readOverlap >= smallerWidth * 0.35;
      });
      if (stacksVerticallyWithBand) {
        bands.add([item]);
        continue;
      }

      final bandCrossMin = lastBand
          .map((e) => e.crossMin)
          .reduce(math.min);
      final bandCrossMax = lastBand
          .map((e) => e.crossMax)
          .reduce(math.max);
      final verticalOverlap =
          math.min(bandCrossMax, item.crossMax) -
          math.max(bandCrossMin, item.crossMin);
      final minItemHeight = math.min(
        lastBand.map((e) => e.crossHeight).reduce(math.min),
        item.crossHeight,
      );
      final substantialVerticalOverlap =
          minItemHeight > 0 && verticalOverlap >= minItemHeight * 0.5;
      final centerDiff = (item.crossCenter - lastBand.first.crossCenter).abs();
      if (substantialVerticalOverlap || centerDiff <= bandThreshold) {
        lastBand.add(item);
      } else {
        bands.add([item]);
      }
    }

    final result = <_BlockGeometry>[];
    for (final band in bands) {
      band.sort((a, b) {
        final read = a.readMin.compareTo(b.readMin);
        return read != 0 ? read : a.crossMin.compareTo(b.crossMin);
      });
      result.addAll(band);
    }
    return result;
  }

  static double _medianLineCrossExtent(List<_BlockGeometry> items) {
    final sizes = <double>[];
    for (final item in items) {
      for (final line in item.block.lines) {
        final g = _LineGeometry.from(line);
        if (g.crossExtent.isFinite && g.crossExtent > 0) {
          sizes.add(g.crossExtent);
        }
      }
    }
    if (sizes.isEmpty) {
      for (final item in items) {
        if (item.crossHeight.isFinite && item.crossHeight > 0) {
          sizes.add(item.crossHeight);
        }
      }
    }
    if (sizes.isEmpty) return 12.0;
    sizes.sort();
    final mid = sizes.length ~/ 2;
    return sizes.length.isOdd
        ? sizes[mid]
        : (sizes[mid - 1] + sizes[mid]) / 2;
  }

  static OcrBlockData _orderBlock(
    OcrBlockData block, {
    required TextOrientation fallbackOrientation,
  }) {
    final geoms = [for (final line in block.lines) _LineGeometry.from(line)];
    if (geoms.length < 2) {
      return OcrBlockData(
        text: block.text,
        boundingBox: block.boundingBox,
        lines: List.unmodifiable(block.lines),
      );
    }

    final blockOrientation = _dominantOrientation(
      geoms,
      fallback: fallbackOrientation,
    );
    final blockAxis = readingAxisFor(blockOrientation);
    final blockExtent = _extent(block.boundingBox, blockAxis);

    final split = _detectColumnSplit(geoms, blockExtent);
    final orderedLines = <OcrLineData>[];
    if (split != null) {
      final left = <_LineGeometry>[];
      final right = <_LineGeometry>[];
      for (final geom in geoms) {
        (geom.readPosition < split ? left : right).add(geom);
      }
      if (left.length >= 2 && right.length >= 2) {
        left.sort(_compareWithinBand);
        right.sort(_compareWithinBand);
        orderedLines.addAll(left.map((g) => g.line));
        orderedLines.addAll(right.map((g) => g.line));
      }
    }
    if (orderedLines.isEmpty) {
      orderedLines.addAll(_orderByBands(geoms));
    }

    return OcrBlockData(
      text: block.text,
      boundingBox: block.boundingBox,
      lines: List.unmodifiable(orderedLines),
    );
  }

  static List<OcrLineData> _orderByBands(List<_LineGeometry> geoms) {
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

    final bands = <List<_LineGeometry>>[];
    for (final geom in sorted) {
      final stacksVertically =
          bands.isNotEmpty &&
          bands.last.any((existing) {
            final aMin = existing.readPosition - existing.readExtent / 2;
            final aMax = existing.readPosition + existing.readExtent / 2;
            final bMin = geom.readPosition - geom.readExtent / 2;
            final bMax = geom.readPosition + geom.readExtent / 2;
            final overlap = math.min(aMax, bMax) - math.max(aMin, bMin);
            final smallerWidth = math.min(existing.readExtent, geom.readExtent);
            return smallerWidth > 0 && overlap >= smallerWidth * 0.35;
          });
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

  static int _compareWithinBand(_LineGeometry a, _LineGeometry b) {
    final along = a.readPosition.compareTo(b.readPosition);
    if (along != 0) return along;
    final cross = a.crossPosition.compareTo(b.crossPosition);
    return cross != 0
        ? cross
        : a.line.boundingBox.top.compareTo(b.line.boundingBox.top);
  }

  static int _compareBlocks(
    OcrBlockData a,
    OcrBlockData b,
    TextOrientation documentOrientation,
    Offset documentAxis,
    Offset documentCross,
  ) {
    final aOrientation = _blockOrientation(a, documentOrientation);
    final bOrientation = _blockOrientation(b, documentOrientation);
    if (aOrientation == documentOrientation &&
        bOrientation == documentOrientation) {
      final aGeometry = _BlockGeometry.from(a, documentAxis, documentCross);
      final bGeometry = _BlockGeometry.from(b, documentAxis, documentCross);
      // Compare in document coordinates, not screen coordinates. Screen-top
      // becomes document-bottom after a 180-degree mapping.
      final cross = aGeometry.crossMin.compareTo(bGeometry.crossMin);
      if (cross != 0) return cross;
      final read = aGeometry.readMin.compareTo(bGeometry.readMin);
      if (read != 0) return read;
    }
    final top = a.boundingBox.top.compareTo(b.boundingBox.top);
    if (top != 0) return top;
    final left = a.boundingBox.left.compareTo(b.boundingBox.left);
    if (left != 0) return left;

    // Equal visual origin: keep document-orientation preference only as a
    // deterministic tie-breaker, never to hide a vertical block.
    final aPriority = aOrientation == documentOrientation ? 0 : 1;
    final bPriority = bOrientation == documentOrientation ? 0 : 1;
    return aPriority.compareTo(bPriority);
  }

  static TextOrientation _blockOrientation(
    OcrBlockData block,
    TextOrientation fallback,
  ) {
    return _dominantOrientation([
      for (final line in block.lines) _LineGeometry.from(line),
    ], fallback: fallback);
  }

  static TextOrientation _dominantOrientation(
    List<_LineGeometry> geoms, {
    required TextOrientation fallback,
  }) {
    final votes = <TextOrientation, double>{
      for (final value in TextOrientation.values) value: 0,
    };
    for (final geom in geoms) {
      final estimate = geom.estimate;
      votes[estimate.orientation] =
          votes[estimate.orientation]! + math.max(0.2, estimate.confidence);
    }
    var winner = fallback;
    for (final entry in votes.entries) {
      if (entry.value > votes[winner]! ||
          (entry.value == votes[winner]! &&
              entry.key.quarterTurns < winner.quarterTurns)) {
        winner = entry.key;
      }
    }
    return winner;
  }

  /// Deteksi dua kolom di dalam satu blok memakai proyeksi sumbu baca.
  static double? _detectColumnSplit(
    List<_LineGeometry> geoms,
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

  static double _extent(Rect box, Offset axis) =>
      box.width * axis.dx.abs() + box.height * axis.dy.abs();
}

class _LineGeometry {
  final OcrLineData line;
  final TextOrientationEstimate estimate;
  final Offset axis;
  final Offset cross;
  final double readPosition;
  final double crossPosition;
  final double readExtent;
  final double crossExtent;

  const _LineGeometry({
    required this.line,
    required this.estimate,
    required this.axis,
    required this.cross,
    required this.readPosition,
    required this.crossPosition,
    required this.readExtent,
    required this.crossExtent,
  });

  factory _LineGeometry.from(OcrLineData line) {
    final estimate =
        line.orientation ?? TextOrientationAnalyzer.analyzeLine(line);
    final expected = readingAxisFor(
      estimate.orientation,
      skewDegrees: estimate.skewDegrees,
    );
    var axis = expected;

    final words = line.elements.where((w) => w.text.trim().isNotEmpty).toList();
    if (words.length >= 2) {
      final first = words.first.boundingBox.center;
      final last = words.last.boundingBox.center;
      final dx = last.dx - first.dx;
      final dy = last.dy - first.dy;
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance > 1) {
        var candidate = Offset(dx / distance, dy / distance);
        final alignment =
            candidate.dx * expected.dx + candidate.dy * expected.dy;
        if (alignment < 0) candidate = -candidate;
        axis = candidate;
      }
    }

    final cross = crossAxisFor(axis);
    final center = line.boundingBox.center;
    return _LineGeometry(
      line: line,
      estimate: estimate,
      axis: axis,
      cross: cross,
      readPosition: center.dx * axis.dx + center.dy * axis.dy,
      crossPosition: center.dx * cross.dx + center.dy * cross.dy,
      readExtent: OrientationAwareReadingOrder._extent(line.boundingBox, axis),
      crossExtent: OrientationAwareReadingOrder._extent(
        line.boundingBox,
        cross,
      ),
    );
  }
}

class _BlockGeometry {
  final OcrBlockData block;
  final TextOrientation orientation;
  final double readMin;
  final double readMax;
  final double crossMin;
  final double crossMax;

  double get readWidth => readMax - readMin;
  double get crossHeight => crossMax - crossMin;
  double get crossCenter => (crossMin + crossMax) / 2;

  const _BlockGeometry({
    required this.block,
    required this.orientation,
    required this.readMin,
    required this.readMax,
    required this.crossMin,
    required this.crossMax,
  });

  factory _BlockGeometry.from(OcrBlockData block, Offset axis, Offset cross) {
    final center = block.boundingBox.center;
    final readExtent =
        OrientationAwareReadingOrder._extent(block.boundingBox, axis) / 2;
    final crossExtent =
        OrientationAwareReadingOrder._extent(block.boundingBox, cross) / 2;
    final readCenter = center.dx * axis.dx + center.dy * axis.dy;
    final crossCenter = center.dx * cross.dx + center.dy * cross.dy;
    final geoms = [for (final line in block.lines) _LineGeometry.from(line)];
    return _BlockGeometry(
      block: block,
      orientation: OrientationAwareReadingOrder._dominantOrientation(
        geoms,
        fallback: TextOrientation.up,
      ),
      readMin: readCenter - readExtent,
      readMax: readCenter + readExtent,
      crossMin: crossCenter - crossExtent,
      crossMax: crossCenter + crossExtent,
    );
  }
}

class _ColumnGeometry {
  final List<_BlockGeometry> items;

  _ColumnGeometry(this.items);

  double get readMin => items.map((i) => i.readMin).reduce(math.min);
  double get readMax => items.map((i) => i.readMax).reduce(math.max);
  double get readWidth => readMax - readMin;
  double get crossMin => items.map((i) => i.crossMin).reduce(math.min);
  double get crossMax => items.map((i) => i.crossMax).reduce(math.max);
  double get crossHeight => crossMax - crossMin;
}
