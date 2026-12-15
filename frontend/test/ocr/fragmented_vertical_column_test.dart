import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/image_area/logic/lens_selection_helper.dart';
import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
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

  group('Regresi DORONG + PUSH (deduplikasi & pemisahan paragraf)', () {
    test(
      'mergeIntoPage tidak menduplikasi huruf Pass 1 yang bertumpuk dengan recovery',
      () {
        final basePage = OcrPage(
          blocks: [
            // Pass 1 mendeteksi D (tepi sedikit di atas strip) dan O, serta PUSH
            const OcrBlock(
              text: 'D',
              boundingBox: Rect.fromLTWH(200, 90, 60, 70),
              lines: [
                OcrLine(
                  text: 'D',
                  boundingBox: Rect.fromLTWH(200, 90, 60, 70),
                  confidence: 0.72,
                ),
              ],
            ),
            const OcrBlock(
              text: 'O',
              boundingBox: Rect.fromLTWH(204, 175, 60, 70),
              lines: [
                OcrLine(
                  text: 'O',
                  boundingBox: Rect.fromLTWH(204, 175, 60, 70),
                  confidence: 0.75,
                ),
              ],
            ),
            const OcrBlock(
              text: 'PUSH',
              boundingBox: Rect.fromLTWH(215, 620, 100, 36),
              lines: [
                OcrLine(
                  text: 'PUSH',
                  boundingBox: Rect.fromLTWH(215, 620, 100, 36),
                  confidence: 0.96,
                ),
              ],
            ),
          ],
        );

        final recovered = [
          const OcrLine(
            text: 'D',
            boundingBox: Rect.fromLTWH(202, 95, 58, 66),
            confidence: 0.95,
          ),
          // Simulasi duplikat dari strip kedua yang bertumpuk
          const OcrLine(
            text: 'D',
            boundingBox: Rect.fromLTWH(204, 98, 56, 64),
            confidence: 0.80,
          ),
          const OcrLine(
            text: 'O',
            boundingBox: Rect.fromLTWH(206, 178, 58, 66),
            confidence: 0.96,
          ),
          const OcrLine(
            text: 'R',
            boundingBox: Rect.fromLTWH(210, 260, 58, 66),
            confidence: 0.95,
          ),
          const OcrLine(
            text: 'O',
            boundingBox: Rect.fromLTWH(214, 342, 58, 66),
            confidence: 0.96,
          ),
          const OcrLine(
            text: 'N',
            boundingBox: Rect.fromLTWH(218, 424, 58, 66),
            confidence: 0.95,
          ),
          const OcrLine(
            text: 'G',
            boundingBox: Rect.fromLTWH(222, 506, 58, 66),
            confidence: 0.94,
          ),
        ];

        final merged = StackedVerticalOcrHelper.mergeIntoPage(
          basePage: basePage,
          replacedStrips: const [Rect.fromLTWH(195, 130, 95, 450)],
          recoveredLines: recovered,
        );

        final texts = merged.blocks
            .expand((b) => b.lines)
            .map((l) => l.text)
            .toList();
        expect(texts, ['PUSH', 'D', 'O', 'R', 'O', 'N', 'G']);
      },
    );

    test(
      'LensSelectionHelper memisahkan kolom vertikal DORONG dari PUSH menjadi 2 paragraf bersih',
      () {
        final chars = 'DORONG';
        final lines = <OcrLineData>[
          for (var i = 0; i < chars.length; i++)
            OcrLineData(
              text: chars[i],
              boundingBox: Rect.fromLTWH(
                200 + i * 8.0,
                100 + i * 76.0,
                56,
                64,
              ),
              blockIndex: i,
            ),
          const OcrLineData(
            text: 'PUSH',
            boundingBox: Rect.fromLTWH(235, 575, 100, 36),
            blockIndex: 6,
          ),
        ];

        final result = LensSelectionHelper.selectTextInCrop(
          rawLines: lines,
          imageCropRect: const Rect.fromLTWH(150, 50, 250, 620),
          originalImageSize: imageSize,
        );

        expect(result.hasText, isTrue);
        expect(result.formattedResult, isNotNull);
        expect(
          result.formattedResult!.paragraphs.map((p) => p.text).toList(),
          ['D\nO\nR\nO\nN\nG', 'PUSH'],
        );
      },
    );
  });
}
