import 'package:flutter/foundation.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/orientation_aware_reading_order.dart';
import 'package:eye_lens/services/ocr/text_line_cleaner.dart';
import 'package:eye_lens/services/ocr/text_paragraph_builder.dart';

/// Konfigurasi dan ambang batas aturan perapian teks OCR.
class TextFormatterConfig {
  /// Ambang faktor vertikal antar baris untuk memicu paragraf baru (0.8x tinggi median).
  static const double verticalGapFactor = 0.8;

  /// Ambang faktor indentasi baris berikutnya untuk memicu paragraf baru (1.0x tinggi median).
  static const double indentFactor = 1.0;

  /// Rasio lebar baris terhadap lebar kolom untuk mendeteksi penutup paragraf (< 70% lebar kolom).
  static const double paragraphEndWidthRatio = 0.7;

  /// Jeda antar paragraf saat pembacaan TTS dalam milidetik.
  static const int paragraphPauseMs = 300;

  /// Regex deteksi penanda item daftar (misal: "1.", "1)", "a.", "a)", "•", "-", "*").
  static final RegExp listPrefixRegex = RegExp(
    r'^(\d+[\.\)]|[a-zA-Z][\.\)]|[\u2022\u2023\u25E6\u2043\u2219\*\-\u2013\u2014]|â€¢|â€“|â€”)\s+',
  );
}

/// Layanan murni untuk merapikan hasil OCR berbasis struktur spasial (bounding box) dan teks.
///
/// Alur Perapian Teks OCR:
/// 1. [OcrService] / [LensSelectionHelper] mengirim [OcrDocumentData].
/// 2. [TextFormatter] *(di sini)* mengorkestrasi [OrientationAwareReadingOrder], [TextLineCleaner], dan [TextParagraphBuilder].
/// 3. Hasil [FormattedTextResult] dipakai oleh [SpeechScreen] untuk pembacaan TTS dan sorotan kata.
class TextFormatter {
  /// Memformat dokumen OCR menggunakan isolate worker (compute) agar UI tidak terblokir.
  static Future<FormattedTextResult> formatWithCompute(
    OcrDocumentData data,
  ) async {
    try {
      return await compute(_computeEntry, data);
    } catch (e) {
      debugPrint('[TextFormatter] Isolate error, fallback to synchronous: $e');
      return format(data);
    }
  }

  static FormattedTextResult _computeEntry(OcrDocumentData data) {
    return TextFormatter.format(data);
  }

  /// Fungsi murni utama: memformat dokumen OCR menjadi daftar paragraf dan kata berindeks.
  static FormattedTextResult format(OcrDocumentData data) {
    if (data.blocks.isEmpty) {
      return formatRawText(data.rawText);
    }

    final allLines = TextLineCleaner.collectValidLines(data.blocks);
    if (allLines.isEmpty) {
      return formatRawText(data.rawText);
    }

    final orderedBlocks = OrientationAwareReadingOrder.resolve(data.blocks);
    final rawParagraphs = <RawParagraphAccumulator>[];

    int index = 0;
    while (index < orderedBlocks.length) {
      final block = orderedBlocks[index];
      if (block.lines.length == 1) {
        final run = <OcrLineData>[];
        while (index < orderedBlocks.length &&
            orderedBlocks[index].lines.length == 1) {
          run.add(orderedBlocks[index].lines.single);
          index++;
        }
        TextParagraphBuilder.processSingleLineBlockRun(
          lines: run,
          outputParagraphs: rawParagraphs,
        );
      } else {
        TextParagraphBuilder.processBlockLines(
          block: block,
          safeMedianHeight: TextLineCleaner.safeMedianLineHeight(block.lines),
          outputParagraphs: rawParagraphs,
        );
        index++;
      }
    }

    if (rawParagraphs.isEmpty) {
      return formatRawText(data.rawText);
    }

    return TextParagraphBuilder.buildFormattedResult(rawParagraphs);
  }

  /// Fallback untuk memformat teks mentah jika tidak ada data posisi/koordinat.
  static FormattedTextResult formatRawText(String rawText) {
    if (rawText.isEmpty) return FormattedTextResult.empty;
    return TextParagraphBuilder.buildFormattedResult([
      for (final line in rawText.split('\n'))
        RawParagraphAccumulator(isListItem: TextLineCleaner.isListItem(line))
          ..appendLine(line, isFirstLine: true),
    ], paragraphSeparator: '\n');
  }
}
