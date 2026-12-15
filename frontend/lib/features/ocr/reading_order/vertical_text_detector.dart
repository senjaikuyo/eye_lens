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
          ..sort((a, b) {
            final dy = a.boundingBox.center.dy.compareTo(
              b.boundingBox.center.dy,
            );
            return dy != 0
                ? dy
                : a.boundingBox.center.dx.compareTo(b.boundingBox.center.dx);
          });
    // Bound geometry work for pathological OCR output. No image is retained.
    if (letters.length < minimumCharacters || letters.length > 256) {
      return const [];
    }
    final columns = <List<OcrLineData>>[];
    final consumed = <OcrLineData>{};
    for (var start = 0; start < letters.length; start++) {
      final anchor = letters[start];
      if (consumed.contains(anchor)) continue;

      // Rangkai huruf dari atas ke bawah berdasarkan kedekatan horizontal
      // terhadap huruf tepat sebelumnya agar papan yang sedikit miring
      // (mis. DORONG miring 5°–12°) tetap menyatu dalam 1 kolom.
      final group = <OcrLineData>[anchor];
      final localUsed = <OcrLineData>{anchor};
      while (true) {
        final prev = group.last;
        OcrLineData? nextBest;
        var nextBestDy = double.infinity;
        for (final candidate in letters) {
          if (consumed.contains(candidate) || localUsed.contains(candidate)) {
            continue;
          }
          final dy = candidate.boundingBox.center.dy - prev.boundingBox.center.dy;
          if (dy <= 0) continue;
          final refH = (prev.boundingBox.height + candidate.boundingBox.height) / 2;
          final dx = (candidate.boundingBox.center.dx - prev.boundingBox.center.dx).abs();
          if (dx <= refH * maxCenterSpreadFactor && dy < nextBestDy) {
            nextBestDy = dy;
            nextBest = candidate;
          }
        }
        if (nextBest == null) break;
        group.add(nextBest);
        localUsed.add(nextBest);
      }
      if (group.length < minimumCharacters) continue;
      // Tolak serial angka murni (misal 000/12345); kolom vertikal harus
      // memuat minimal satu huruf alfabet.
      if (!group.any((l) => _letter.hasMatch(l.text.trim()))) continue;
      // Reject list labels next to longer text or adjacent horizontal letters,
      // while allowing two separate vertical signs side-by-side (e.g. DORONG | TARIK).
      final hasRowContent = group.any(
        (l) => lines.any((other) {
          if (identical(l, other) || group.contains(other)) return false;
          final otherTrimmed = other.text.trim();
          if (otherTrimmed.isEmpty) return false;
          final sameRow =
              (other.boundingBox.center.dy - l.boundingBox.center.dy).abs() <
              l.boundingBox.height * .5;
          if (!sameRow) return false;
          if (otherTrimmed.length > 1) return true;
          final horizGap = max(
            0.0,
            max(l.boundingBox.left, other.boundingBox.left) -
                min(l.boundingBox.right, other.boundingBox.right),
          );
          return horizGap <= l.boundingBox.height * 2.5;
        }),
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
      // Pastikan kemiringan horizontal antar huruf konsisten (bukan zig-zag acak).
      final dxSteps = List.generate(
        group.length - 1,
        (i) =>
            group[i + 1].boundingBox.center.dx - group[i].boundingBox.center.dx,
      );
      final meanDx = dxSteps.reduce((a, b) => a + b) / dxSteps.length;
      if (dxSteps.any((d) => d.abs() > height * maxCenterSpreadFactor) ||
          dxSteps.any((d) => (d - meanDx).abs() > height * maxCenterSpreadFactor)) {
        continue;
      }
      columns.add(List.unmodifiable(group));
      consumed.addAll(group);
    }
    return List.unmodifiable(columns);
  }
}
