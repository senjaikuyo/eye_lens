import 'dart:math';
import 'dart:ui';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/models/text_orientation.dart';
import 'package:eye_lens/services/ocr/text_formatter.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';

/// Utilitas pembersihan dan penggabungan fragmen baris OCR berbasis geometri.
///
/// Alur Perapian Teks OCR:
/// 1. [TextFormatter] menerima [OcrDocumentData] hasil [OcrService].
/// 2. [TextLineCleaner] *(di sini)* menyaring baris kosong, menghitung tinggi median, dan menggabungkan fragmen sebaris menjadi [VisualRow].
/// 3. [TextParagraphBuilder] menyusun baris menjadi paragraf logis dan [FormattedTextResult].
class TextLineCleaner {
  const TextLineCleaner._();

  /// Mengumpulkan semua baris non-kosong dari daftar blok OCR.
  static List<OcrLineData> collectValidLines(List<OcrBlockData> blocks) {
    final allLines = <OcrLineData>[];
    for (final block in blocks) {
      for (final line in block.lines) {
        if (line.text.trim().isNotEmpty) {
          allLines.add(line);
        }
      }
    }
    return allLines;
  }

  /// Menghitung tinggi median baris dalam satu blok (minimal 12.0 px).
  static double safeMedianLineHeight(List<OcrLineData> lines) {
    final heights =
        lines
            .map((l) => l.boundingBox.height)
            .where((h) => h > 0 && h.isFinite)
            .toList()
          ..sort();
    if (heights.isEmpty) return 12.0;

    final middle = heights.length ~/ 2;
    final median = heights.length.isOdd
        ? heights[middle]
        : (heights[middle - 1] + heights[middle]) / 2;
    return max(12.0, median);
  }

  /// Mengecek apakah teks baris diawali penanda item daftar (angka, huruf, bullet).
  static bool isListItem(String lineText) {
    return TextFormatterConfig.listPrefixRegex.hasMatch(lineText);
  }

  /// Menggabungkan rangkaian fragmen satu-baris pada satu baris visual yang sama.
  static List<VisualRow> mergeIntoVisualRows(List<OcrLineData> lines) {
    if (lines.isEmpty) return const [];

    final dominantOrientation = TextOrientationAnalyzer.analyze(
      lines,
    ).dominantOrientation;
    final readAxis = readingAxisFor(dominantOrientation);
    final crossAxis = crossAxisFor(readAxis);

    final segments = [
      for (final line in lines)
        ProjectedSegment.from(
          line: line,
          fallbackOrientation: dominantOrientation,
          readAxis: readAxis,
          crossAxis: crossAxis,
        ),
    ];

    final rows = <VisualRow>[];
    for (final segment in segments) {
      if (rows.isNotEmpty && isSameVisualRow(rows.last.lastSegment, segment)) {
        rows.last.append(segment);
      } else {
        rows.add(VisualRow(segment));
      }
    }
    return rows;
  }

  /// Menilai apakah dua fragmen berurutan berada pada baris visual yang sama.
  static bool isSameVisualRow(ProjectedSegment prev, ProjectedSegment curr) {
    if (prev.orientation != curr.orientation) return false;

    final minCrossHeight = max(1.0, min(prev.crossHeight, curr.crossHeight));
    if (curr.readCenter <= prev.readCenter) return false;
    if (curr.readMin < prev.readMax - minCrossHeight * 0.5) return false;

    final crossOverlap =
        min(prev.crossMax, curr.crossMax) - max(prev.crossMin, curr.crossMin);
    if (crossOverlap >= minCrossHeight * 0.4) {
      return true;
    }

    final centerDelta = (curr.crossCenter - prev.crossCenter).abs();
    return centerDelta <= minCrossHeight * 0.55;
  }
}

/// Proyeksi koordinat satu baris OCR pada sumbu baca dan sumbu cross dokumen.
class ProjectedSegment {
  final String text;
  final TextOrientation orientation;
  final double readMin;
  final double readMax;
  final double crossMin;
  final double crossMax;

  const ProjectedSegment({
    required this.text,
    required this.orientation,
    required this.readMin,
    required this.readMax,
    required this.crossMin,
    required this.crossMax,
  });

  double get readCenter => (readMin + readMax) / 2.0;
  double get crossCenter => (crossMin + crossMax) / 2.0;
  double get crossHeight => max(1.0, crossMax - crossMin);

  factory ProjectedSegment.from({
    required OcrLineData line,
    required TextOrientation fallbackOrientation,
    required Offset readAxis,
    required Offset crossAxis,
  }) {
    final rect = line.boundingBox;
    final corners = [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ];
    double readMin = double.infinity;
    double readMax = double.negativeInfinity;
    double crossMin = double.infinity;
    double crossMax = double.negativeInfinity;

    for (final corner in corners) {
      final readProj = corner.dx * readAxis.dx + corner.dy * readAxis.dy;
      final crossProj = corner.dx * crossAxis.dx + corner.dy * crossAxis.dy;
      if (readProj < readMin) readMin = readProj;
      if (readProj > readMax) readMax = readProj;
      if (crossProj < crossMin) crossMin = crossProj;
      if (crossProj > crossMax) crossMax = crossProj;
    }

    return ProjectedSegment(
      text: line.text,
      orientation: line.orientation?.orientation ?? fallbackOrientation,
      readMin: readMin,
      readMax: readMax,
      crossMin: crossMin,
      crossMax: crossMax,
    );
  }
}

/// Baris visual hasil penggabungan satu atau beberapa fragmen horizontal.
class VisualRow {
  String _text;
  final TextOrientation orientation;
  double readMin;
  double readMax;
  double crossMin;
  double crossMax;
  ProjectedSegment lastSegment;

  VisualRow(ProjectedSegment first)
    : _text = first.text,
      orientation = first.orientation,
      readMin = first.readMin,
      readMax = first.readMax,
      crossMin = first.crossMin,
      crossMax = first.crossMax,
      lastSegment = first;

  String get text => _text;
  double get crossHeight => max(1.0, crossMax - crossMin);

  void append(ProjectedSegment next) {
    _text = '${_text.trimRight()} ${next.text.trimLeft()}';
    if (next.readMin < readMin) readMin = next.readMin;
    if (next.readMax > readMax) readMax = next.readMax;
    if (next.crossMin < crossMin) crossMin = next.crossMin;
    if (next.crossMax > crossMax) crossMax = next.crossMax;
    lastSegment = next;
  }
}
