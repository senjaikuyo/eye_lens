import 'dart:math' as math;
import 'dart:ui';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';

/// Utilitas proyeksi geometri dan penentuan orientasi dominan blok/baris OCR.
///
/// Alur Urutan Baca Berbasis Orientasi:
/// 1. [OrientationAwareReadingOrder] menerima daftar [OcrBlockData] dari [TextFormatter].
/// 2. [OrientationGeometryUtils] *(di sini)* memproyeksikan kotak ke [LineGeometry], [BlockGeometry], dan [ColumnGeometry].
/// 3. [OrientationBlockSorter] mengurutkan blok antar-kolom/pita menggunakan XY-Cut dan fallback row-band.
class OrientationGeometryUtils {
  const OrientationGeometryUtils._();

  /// Menghitung panjang proyeksi kotak [box] sepanjang vektor satuan [axis].
  static double extent(Rect box, Offset axis) =>
      box.width * axis.dx.abs() + box.height * axis.dy.abs();

  /// Menentukan orientasi dominan dari satu blok berdasarkan baris-barisnya.
  static TextOrientation blockOrientation(
    OcrBlockData block,
    TextOrientation fallback,
  ) {
    return dominantOrientation([
      for (final line in block.lines) LineGeometry.from(line),
    ], fallback: fallback);
  }

  /// Menentukan orientasi pemenang melalui voting berbobot confidence.
  static TextOrientation dominantOrientation(
    List<LineGeometry> geoms, {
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
      final isHigher = entry.value > votes[winner]!;
      final isTieBreak =
          entry.value == votes[winner]! &&
          entry.key.quarterTurns < winner.quarterTurns;
      if (isHigher || isTieBreak) {
        winner = entry.key;
      }
    }
    return winner;
  }

  /// Menghitung tinggi median baris (pada sumbu cross) dari daftar blok.
  static double medianLineCrossExtent(List<BlockGeometry> items) {
    final sizes = <double>[];
    for (final item in items) {
      for (final line in item.block.lines) {
        final g = LineGeometry.from(line);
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
}

/// Representasi geometri satu baris OCR yang diproyeksikan ke sumbu baca & cross.
class LineGeometry {
  final OcrLineData line;
  final TextOrientationEstimate estimate;
  final Offset axis;
  final Offset cross;
  final double readPosition;
  final double crossPosition;
  final double readExtent;
  final double crossExtent;

  const LineGeometry({
    required this.line,
    required this.estimate,
    required this.axis,
    required this.cross,
    required this.readPosition,
    required this.crossPosition,
    required this.readExtent,
    required this.crossExtent,
  });

  factory LineGeometry.from(OcrLineData line) {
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
    return LineGeometry(
      line: line,
      estimate: estimate,
      axis: axis,
      cross: cross,
      readPosition: center.dx * axis.dx + center.dy * axis.dy,
      crossPosition: center.dx * cross.dx + center.dy * cross.dy,
      readExtent: OrientationGeometryUtils.extent(line.boundingBox, axis),
      crossExtent: OrientationGeometryUtils.extent(line.boundingBox, cross),
    );
  }
}

/// Representasi geometri satu blok OCR dalam koordinat sumbu baca & cross dokumen.
class BlockGeometry {
  final OcrBlockData block;
  final TextOrientation orientation;
  final double readMin;
  final double readMax;
  final double crossMin;
  final double crossMax;

  double get readWidth => readMax - readMin;
  double get crossHeight => crossMax - crossMin;
  double get crossCenter => (crossMin + crossMax) / 2;

  const BlockGeometry({
    required this.block,
    required this.orientation,
    required this.readMin,
    required this.readMax,
    required this.crossMin,
    required this.crossMax,
  });

  factory BlockGeometry.from(OcrBlockData block, Offset axis, Offset cross) {
    final center = block.boundingBox.center;
    final readExtent =
        OrientationGeometryUtils.extent(block.boundingBox, axis) / 2;
    final crossExtent =
        OrientationGeometryUtils.extent(block.boundingBox, cross) / 2;
    final readCenter = center.dx * axis.dx + center.dy * axis.dy;
    final crossCenter = center.dx * cross.dx + center.dy * cross.dy;
    final geoms = [for (final line in block.lines) LineGeometry.from(line)];
    return BlockGeometry(
      block: block,
      orientation: OrientationGeometryUtils.dominantOrientation(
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

/// Agregasi batas geometri untuk satu kolom hasil pemotongan vertikal.
class ColumnGeometry {
  final List<BlockGeometry> items;

  ColumnGeometry(this.items);

  double get readMin => items.map((i) => i.readMin).reduce(math.min);
  double get readMax => items.map((i) => i.readMax).reduce(math.max);
  double get readWidth => readMax - readMin;
  double get crossMin => items.map((i) => i.crossMin).reduce(math.min);
  double get crossMax => items.map((i) => i.crossMax).reduce(math.max);
  double get crossHeight => crossMax - crossMin;
}
