import 'dart:math' as math;
import 'dart:ui';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/stacked_vertical_ocr_helper.dart';

/// Pemeta dan penggabung hasil OCR kanvas horizontal kembali ke [OcrPage] vertikal.
///
/// Alur Pemulihan Teks Vertikal Bertumpuk:
/// 1. [StackedVerticalDetector] menemukan kandidat strip vertikal.
/// 2. [StackedVerticalSegmenter] dan [StackedVerticalOcrHelper] membuat [HorizontalStripCanvas] untuk dibaca [OcrEngine].
/// 3. [StackedVerticalMerger] *(di sini)* memetakan karakter ke koordinat vertikal asli, mengevaluasi kualitas pemulihan, dan menggabungkannya ke [OcrPage].
class StackedVerticalMerger {
  const StackedVerticalMerger._();

  /// Memetakan hasil pengenalan OCR dari [canvas] horizontal kembali ke daftar
  /// [OcrLine] individual pada koordinat vertikal aslinya (atas ke bawah).
  static List<OcrLine> mapHorizontalRecognitionToVerticalLines({
    required OcrPage recognizedCanvas,
    required HorizontalStripCanvas canvas,
  }) {
    final slots = canvas.slots;
    if (slots.isEmpty || recognizedCanvas.blocks.isEmpty) return const [];

    final recognizedChars = _extractPositionedChars(recognizedCanvas);
    if (recognizedChars.isEmpty) return const [];
    recognizedChars.sort((a, b) => a.centerX.compareTo(b.centerX));

    if (recognizedChars.length == slots.length) {
      return [
        for (var i = 0; i < slots.length; i++)
          _buildSingleSlotLine(
            text: recognizedChars[i].text,
            rect: slots[i].originalRect,
            confidence: recognizedChars[i].confidence,
          ),
      ];
    }

    return _mapSpatiallyToSlots(recognizedChars, slots, canvas.gapX);
  }

  /// Memutuskan apakah hasil pemulihan vertikal bertumpuk lebih baik dibanding
  /// hasil pass 1 pada wilayah strip.
  static bool shouldAcceptRecovery({
    required List<OcrLine> recoveredLines,
    required List<OcrLineData> existingLinesInStrip,
  }) {
    if (recoveredLines.isEmpty) return false;

    final recoveredChars = recoveredLines
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    if (recoveredChars < 2) return false;
    if (existingLinesInStrip.isEmpty) return true;

    final existingChars = existingLinesInStrip
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    if (existingChars == 0) return true;

    final recoveredConf = _averageConfidence(
      recoveredLines.map((l) => l.confidence),
    );
    final existingConf = _averageConfidence(
      existingLinesInStrip.map((l) => l.confidence),
    );

    if (recoveredConf >= 0.7 && existingConf < 0.7) return true;
    if (recoveredChars > existingChars && recoveredConf >= existingConf - 0.05) {
      return true;
    }
    return recoveredConf > existingConf + 0.12 &&
        recoveredChars >= existingChars;
  }

  /// Menggabungkan hasil pemulihan vertikal ke [basePage] dengan mengganti blok
  /// pada [replacedStrips] atau yang bertumpuk kuat dengan [recoveredLines].
  static OcrPage mergeIntoPage({
    required OcrPage basePage,
    required List<Rect> replacedStrips,
    required List<OcrLine> recoveredLines,
  }) {
    if (recoveredLines.isEmpty) return basePage;

    final dedupedRecovered = _deduplicateRecoveredLines(recoveredLines);
    if (dedupedRecovered.isEmpty) return basePage;

    final keptBlocks = <OcrBlock>[];
    for (final block in basePage.blocks) {
      final retainedLines = block.lines.where((line) {
        final box = line.boundingBox;
        final insideStrip = replacedStrips.any(
          (strip) =>
              strip.inflate(4).contains(box.center) ||
              _overlapRatio(box, strip) >= 0.35,
        );
        if (insideStrip) return false;
        return !dedupedRecovered.any(
          (rec) => _overlapRatio(box, rec.boundingBox) >= 0.35,
        );
      }).toList();
      if (retainedLines.isEmpty) continue;

      final bounds = retainedLines
          .map((l) => l.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      keptBlocks.add(
        OcrBlock(
          text: retainedLines.map((l) => l.text).join('\n'),
          boundingBox: bounds,
          lines: retainedLines,
        ),
      );
    }

    for (final line in dedupedRecovered) {
      keptBlocks.add(
        OcrBlock(
          text: line.text,
          boundingBox: line.boundingBox,
          lines: [line],
        ),
      );
    }
    return OcrPage(blocks: keptBlocks);
  }

  static List<_PositionedChar> _extractPositionedChars(OcrPage page) {
    final chars = <_PositionedChar>[];
    final sortedLines =
        page.blocks
            .expand((b) => b.lines)
            .where((l) => l.text.trim().isNotEmpty)
            .toList()
          ..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));

    for (final line in sortedLines) {
      if (line.characters.isNotEmpty) {
        final nonEmpty =
            line.characters.where((c) => c.text.trim().isNotEmpty).toList()
              ..sort(
                (a, b) =>
                    a.boundingBox.center.dx.compareTo(b.boundingBox.center.dx),
              );
        for (final ch in nonEmpty) {
          chars.add(
            _PositionedChar(
              text: ch.text.trim(),
              centerX: ch.boundingBox.center.dx,
              confidence: ch.confidence ?? line.confidence,
            ),
          );
        }
        continue;
      }

      final compact = line.text.replaceAll(RegExp(r'\s+'), '');
      if (compact.isEmpty) continue;
      final box = line.boundingBox;
      final step = box.width / compact.length;
      for (var i = 0; i < compact.length; i++) {
        chars.add(
          _PositionedChar(
            text: compact[i],
            centerX: box.left + (i + 0.5) * step,
            confidence: line.confidence,
          ),
        );
      }
    }
    return chars;
  }

  static List<OcrLine> _mapSpatiallyToSlots(
    List<_PositionedChar> recognizedChars,
    List<HorizontalGlyphSlot> slots,
    double gapX,
  ) {
    final slotBuckets = List<List<_PositionedChar>>.generate(
      slots.length,
      (_) => [],
    );
    final halfGap = gapX * 0.75;

    for (final ch in recognizedChars) {
      var bestSlot = -1;
      var bestDistance = double.infinity;
      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        final withinBounds =
            ch.centerX >= slot.canvasLeft - halfGap &&
            ch.centerX <= slot.canvasRight + halfGap;
        final dist = (ch.centerX - slot.canvasCenterX).abs();
        if (withinBounds && dist < bestDistance) {
          bestDistance = dist;
          bestSlot = i;
        }
      }
      if (bestSlot >= 0) slotBuckets[bestSlot].add(ch);
    }

    final result = <OcrLine>[];
    for (var i = 0; i < slots.length; i++) {
      final chars = slotBuckets[i];
      if (chars.isEmpty) continue;
      final confidences = chars
          .map((c) => c.confidence)
          .whereType<double>()
          .toList();
      final avgConf = confidences.isEmpty
          ? null
          : confidences.reduce((a, b) => a + b) / confidences.length;
      result.add(
        _buildSingleSlotLine(
          text: chars.map((c) => c.text).join(),
          rect: slots[i].originalRect,
          confidence: avgConf,
        ),
      );
    }
    return result;
  }

  static OcrLine _buildSingleSlotLine({
    required String text,
    required Rect rect,
    required double? confidence,
  }) {
    return OcrLine(
      text: text,
      boundingBox: rect,
      angle: 0,
      confidence: confidence,
      elements: [
        OcrWord(text: text, boundingBox: rect, confidence: confidence),
      ],
    );
  }

  static List<OcrLine> _deduplicateRecoveredLines(List<OcrLine> lines) {
    if (lines.length <= 1) return lines;
    final kept = <OcrLine>[];
    for (final candidate in lines) {
      var replacedIndex = -1;
      var duplicateFound = false;
      for (var i = 0; i < kept.length; i++) {
        if (_overlapRatio(kept[i].boundingBox, candidate.boundingBox) < 0.35) {
          continue;
        }
        duplicateFound = true;
        if ((candidate.confidence ?? 0.0) > (kept[i].confidence ?? 0.0)) {
          replacedIndex = i;
        }
        break;
      }
      if (!duplicateFound) {
        kept.add(candidate);
      } else if (replacedIndex >= 0) {
        kept[replacedIndex] = candidate;
      }
    }
    return kept;
  }

  static double _overlapRatio(Rect a, Rect b) {
    final inter = a.intersect(b);
    if (inter.width <= 0 || inter.height <= 0) return 0.0;
    final minArea = math.min(a.width * a.height, b.width * b.height);
    if (minArea <= 0) return 0.0;
    return (inter.width * inter.height) / minArea;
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

class _PositionedChar {
  final String text;
  final double centerX;
  final double? confidence;

  const _PositionedChar({
    required this.text,
    required this.centerX,
    this.confidence,
  });
}
