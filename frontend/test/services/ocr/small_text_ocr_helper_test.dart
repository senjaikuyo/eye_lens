import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/small_text_ocr_helper.dart';

OcrLineData _pass1Line(String text) =>
    OcrLineData(text: text, boundingBox: const Rect.fromLTWH(0, 0, 100, 20));

OcrLine _line(String text, double left, double top, double width) => OcrLine(
  text: text,
  boundingBox: Rect.fromLTWH(left, top, width, 90),
  confidence: 0.95,
);

void main() {
  group('shouldAttempt', () {
    test('sedikit hasil dan citra asli lebih besar: coba', () {
      expect(
        SmallTextOcrHelper.shouldAttempt(
          pass1Lines: [_pass1Line('LTI'), _pass1Line('FREE')],
          originalLongest: 2048,
          recognizedLongest: 1280,
        ),
        isTrue,
      );
    });

    test('dokumen normal banyak baris: jangan coba', () {
      expect(
        SmallTextOcrHelper.shouldAttempt(
          pass1Lines: List.generate(20, (i) => _pass1Line('baris $i')),
          originalLongest: 4000,
          recognizedLongest: 1280,
        ),
        isFalse,
      );
    });

    test('citra asli tidak lebih besar: jangan coba', () {
      expect(
        SmallTextOcrHelper.shouldAttempt(
          pass1Lines: [_pass1Line('LTI')],
          originalLongest: 1280,
          recognizedLongest: 1280,
        ),
        isFalse,
      );
    });
  });

  group('planTiles', () {
    test('wilayah tumbler tertutup tile persegi tumpang tindih', () {
      final tiles = SmallTextOcrHelper.planTiles(
        const Rect.fromLTWH(40, 1205, 1414, 634),
      );
      expect(tiles.length, lessThanOrEqualTo(SmallTextOcrHelper.maxTiles));
      expect(tiles.first.left, 40);
      expect(
        tiles.map((t) => t.right).reduce((a, b) => a > b ? a : b),
        greaterThanOrEqualTo(1454),
      );
      for (final tile in tiles) {
        expect(tile.width, SmallTextOcrHelper.tileSize.toDouble());
        expect(tile.height, SmallTextOcrHelper.tileSize.toDouble());
      }
    });

    test('wilayah raksasa tetap dibatasi jumlah tile', () {
      final tiles = SmallTextOcrHelper.planTiles(
        const Rect.fromLTWH(0, 0, 2560, 2560),
      );
      expect(tiles.length, lessThanOrEqualTo(SmallTextOcrHelper.maxTiles));
    });
  });

  group('mergeTileLines', () {
    test('fragmen tile tumbler tersambung menjadi baris utuh', () {
      // Fragmen nyata dari pengujian foto tumbler Afif (tile 640, langkah
      // 320, wilayah dari hasil pass pertama).
      final merged = SmallTextOcrHelper.mergeTileLines([
        (
          tile: const Rect.fromLTWH(40, 1205, 640, 640),
          lines: [
            _line('MILLION', 292, 93, 315),
            _line('BATAM FAB', 296, 248, 343),
            _line('MARJAN PAC', 296, 310, 343),
            _line('GOSP-4 DEVE', 298, 344, 341),
          ],
        ),
        (
          tile: const Rect.fromLTWH(360, 1205, 640, 640),
          lines: [
            _line('BATAM FABRICATION', 0, 239, 624),
            _line('MCDERMOTT', 161, 420, 437),
          ],
        ),
        (
          tile: const Rect.fromLTWH(680, 1205, 640, 640),
          lines: [
            _line('WORKHOURS', 0, 71, 470),
            _line('RICATION YARD', 0, 230, 465),
            _line('KAGE I OFFSHORE', 0, 289, 465),
            _line('LOPMENT PROJECT', 0, 340, 460),
          ],
        ),
      ]);

      final texts = merged.map((l) => l.text).toList();
      expect(texts, contains('MILLION WORKHOURS'));
      expect(texts, contains('BATAM FABRICATION YARD'));
      expect(texts, contains('MARJAN PACKAGE I OFFSHORE'));
      expect(texts, contains('GOSP-4 DEVELOPMENT PROJECT'));
      expect(texts, contains('MCDERMOTT'));
    });

    test('duplikat tile tetangga tidak menggandakan baris', () {
      final merged = SmallTextOcrHelper.mergeTileLines([
        (
          tile: const Rect.fromLTWH(0, 0, 640, 640),
          lines: [_line('MCDERMOTT', 100, 100, 300)],
        ),
        (
          tile: const Rect.fromLTWH(320, 0, 640, 640),
          lines: [_line('MCDERMOTT', -220, 100, 300)],
        ),
      ]);
      expect(merged, hasLength(1));
      expect(merged.single.text, 'MCDERMOTT');
    });
  });

  group('isRicher', () {
    test('hasil tile jauh lebih kaya diterima', () {
      expect(
        SmallTextOcrHelper.isRicher(
          recoveredLines: [
            _line('MILLION WORKHOURS', 0, 0, 400),
            _line('BATAM FABRICATION YARD', 0, 50, 500),
          ],
          pass1Lines: [_pass1Line('LTI'), _pass1Line('FREE')],
        ),
        isTrue,
      );
    });

    test('hasil tile setara ditolak agar tidak regresi', () {
      expect(
        SmallTextOcrHelper.isRicher(
          recoveredLines: [_line('LTI FREE', 0, 0, 200)],
          pass1Lines: [_pass1Line('LTI'), _pass1Line('FREE')],
        ),
        isFalse,
      );
    });
  });
}
