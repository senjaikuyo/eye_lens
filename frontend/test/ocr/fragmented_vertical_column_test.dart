import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/reading_order/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

void main() {
  const imageSize = Size(720, 1280);

  group('StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn', () {
    test('menangkap potongan vertikal DO / RON / N / G dan menggabungkannya jadi 1 strip', () {
      final pass1Lines = [
        const OcrLineData(
          text: 'DO',
          boundingBox: Rect.fromLTWH(260, 100, 180, 260),
          confidence: 0.9,
        ),
        const OcrLineData(
          text: 'RON',
          boundingBox: Rect.fromLTWH(265, 380, 175, 310),
          confidence: 0.85,
        ),
        const OcrLineData(
          text: 'N',
          boundingBox: Rect.fromLTWH(270, 710, 165, 165),
          confidence: 0.92,
        ),
        const OcrLineData(
          text: 'G',
          boundingBox: Rect.fromLTWH(268, 895, 170, 170),
          confidence: 0.88,
        ),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(pass1Lines),
        isTrue,
      );

      final strips = StackedVerticalOcrHelper.selectCandidateStrips(
        detectedRegions: const [],
        pass1Lines: pass1Lines,
        imageSize: imageSize,
      );
      expect(strips.length, 1);
      expect(strips.first.height / strips.first.width, greaterThanOrEqualTo(1.5));
      expect(strips.first.top, lessThanOrEqualTo(100));
      expect(strips.first.bottom, greaterThanOrEqualTo(1065));
    });

    test('menolak kolom angka struk belanja (10, 20, 15, 30)', () {
      final receiptNums = [
        const OcrLineData(text: '10', boundingBox: Rect.fromLTWH(500, 100, 80, 90)),
        const OcrLineData(text: '20', boundingBox: Rect.fromLTWH(500, 200, 80, 90)),
        const OcrLineData(text: '15', boundingBox: Rect.fromLTWH(500, 300, 80, 90)),
        const OcrLineData(text: '30', boundingBox: Rect.fromLTWH(500, 400, 80, 90)),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(receiptNums),
        isFalse,
      );
      expect(
        StackedVerticalOcrHelper.selectCandidateStrips(
          detectedRegions: const [],
          pass1Lines: receiptNums,
          imageSize: imageSize,
        ),
        isEmpty,
      );
    });

    test('menolak daftar bernomor (1., 2., 3., 4.)', () {
      final numbered = [
        const OcrLineData(text: '1.', boundingBox: Rect.fromLTWH(80, 100, 50, 55)),
        const OcrLineData(text: '2.', boundingBox: Rect.fromLTWH(80, 170, 50, 55)),
        const OcrLineData(text: '3.', boundingBox: Rect.fromLTWH(80, 240, 50, 55)),
        const OcrLineData(text: '4.', boundingBox: Rect.fromLTWH(80, 310, 50, 55)),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(numbered),
        isFalse,
      );
    });

    test('menolak kata 3 huruf mendatar di tabel jadwal (Sen, Sel, Rab, Kam)', () {
      final days = [
        const OcrLineData(text: 'Sen', boundingBox: Rect.fromLTWH(80, 100, 120, 48)),
        const OcrLineData(text: 'Sel', boundingBox: Rect.fromLTWH(80, 170, 120, 48)),
        const OcrLineData(text: 'Rab', boundingBox: Rect.fromLTWH(80, 240, 120, 48)),
        const OcrLineData(text: 'Kam', boundingBox: Rect.fromLTWH(80, 310, 120, 48)),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(days),
        isFalse,
      );
    });

    test('menolak huruf pendek jika ada kalimat normal di halaman yang sama', () {
      final exam = [
        const OcrLineData(
          text: 'Pilih jawaban yang benar',
          boundingBox: Rect.fromLTWH(60, 40, 520, 48),
        ),
        const OcrLineData(text: 'AB', boundingBox: Rect.fromLTWH(60, 120, 60, 70)),
        const OcrLineData(text: 'CD', boundingBox: Rect.fromLTWH(60, 210, 60, 70)),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(exam),
        isFalse,
      );
    });

    test('tidak memproses ulang kolom D/O/R/O/N/G yang sudah bersih 1 karakter per baris', () {
      final alreadyClean = [
        const OcrLineData(text: 'D', boundingBox: Rect.fromLTWH(260, 100, 160, 160)),
        const OcrLineData(text: 'O', boundingBox: Rect.fromLTWH(260, 280, 160, 160)),
        const OcrLineData(text: 'R', boundingBox: Rect.fromLTWH(260, 460, 160, 160)),
        const OcrLineData(text: 'O', boundingBox: Rect.fromLTWH(260, 640, 160, 160)),
        const OcrLineData(text: 'N', boundingBox: Rect.fromLTWH(260, 820, 160, 160)),
        const OcrLineData(text: 'G', boundingBox: Rect.fromLTWH(260, 1000, 160, 160)),
      ];

      expect(
        StackedVerticalOcrHelper.looksLikeFragmentedVerticalColumn(alreadyClean),
        isFalse,
      );
    });
  });
}
