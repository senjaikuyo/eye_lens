import 'dart:math';

import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Conservative candidate detection only; never assembles or rewrites text.
class VerticalTextDetector {
  const VerticalTextDetector._();
  static const minimumCharacters = 2;
  static const maxCenterSpreadFactor = .6;
  static const minStepHeightFactor = .7;
  static const maxStepHeightFactor = 2.5;
  static const maxStepDeviationRatio = .35;
  static final _singleGlyph = RegExp(r'^[A-Za-z0]$');
  static final _letter = RegExp(r'^[A-Za-z]$');

  static bool hasStrongCandidate(List<OcrLineData> lines) {
    return characterColumns(lines).isNotEmpty;
  }

  /// Mengembalikan kolom karakter yang dibaca dari atas ke bawah.
  /// Setiap karakter tetap menjadi [OcrLineData] tersendiri; fungsi ini tidak
  /// pernah merangkai karakter menjadi kata.
  static List<List<OcrLineData>> characterColumns(List<OcrLineData> lines) {
    if (lines.length > 1024) return const [];
    final letters =
        lines
            .where(
              (l) =>
                  _singleGlyph.hasMatch(l.text.trim()) &&
                  l.boundingBox.width > 0 &&
                  l.boundingBox.height > 0 &&
                  l.boundingBox.center.dx.isFinite &&
                  l.boundingBox.center.dy.isFinite,
            )
            .toList()
          ..sort(
            (a, b) =>
                a.boundingBox.center.dx.compareTo(b.boundingBox.center.dx),
          );
    // Bound geometry work for pathological OCR output. No image is retained.
    if (letters.length < minimumCharacters || letters.length > 256) {
      return const [];
    }
    final columns = <List<OcrLineData>>[];
    final consumed = <OcrLineData>{};
    for (var start = 0; start < letters.length; start++) {
      final anchor = letters[start];
      if (consumed.contains(anchor)) continue;
      final group =
          letters
              .where(
                (l) =>
                    (l.boundingBox.center.dx - anchor.boundingBox.center.dx)
                        .abs() <=
                    anchor.boundingBox.height * maxCenterSpreadFactor,
              )
              .toList()
            ..sort(
              (a, b) =>
                  a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
            );
      if (group.length < minimumCharacters) continue;
      // Tolak serial angka murni (misal 000/12345); kolom vertikal harus
      // memuat minimal satu huruf alfabet.
      if (!group.any((l) => _letter.hasMatch(l.text.trim()))) continue;
      // Reject list labels next to longer text or numeric serials on same row.
      final hasRowContent = group.any(
        (l) => lines.any(
          (other) =>
              !identical(l, other) &&
              other.text.trim().isNotEmpty &&
              !group.contains(other) &&
              (other.boundingBox.center.dy - l.boundingBox.center.dy).abs() <
                  l.boundingBox.height * .5,
        ),
      );
      if (hasRowContent) continue;
      final heights = group.map((l) => l.boundingBox.height).toList()..sort();
      final height = heights[heights.length ~/ 2];
      final steps = List.generate(
        group.length - 1,
        (i) =>
            group[i + 1].boundingBox.center.dy - group[i].boundingBox.center.dy,
      );
      final mean = steps.reduce((a, b) => a + b) / steps.length;
      if (mean < height * minStepHeightFactor ||
          mean > height * maxStepHeightFactor) {
        continue;
      }
      if (steps.any((s) => (s - mean).abs() > mean * maxStepDeviationRatio)) {
        continue;
      }
      final xs = group.map((l) => l.boundingBox.center.dx);
      if (xs.reduce(max) - xs.reduce(min) > height * maxCenterSpreadFactor) {
        continue;
      }
      columns.add(List.unmodifiable(group));
      consumed.addAll(group);
    }
    return List.unmodifiable(columns);
  }
}
