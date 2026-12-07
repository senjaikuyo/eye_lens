import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/engines/word_box_splitter.dart';

void main() {
  const strategy = ProportionalWordBoxStrategy();
  const box = Rect.fromLTRB(100, 50, 500, 70);

  OcrLine lineWith(String text) =>
      OcrLine(text: text, boundingBox: box, confidence: 0.9);

  group('ProportionalWordBoxStrategy', () {
    test('tidak memecah baris satu kata', () {
      final words = strategy.split(lineWith('TOTAL'));
      expect(words, hasLength(1));
      expect(words.single.text, 'TOTAL');
      expect(words.single.boundingBox, box);
    });

    test('menghasilkan satu box per kata sesuai jumlah kata', () {
      final words = strategy.split(lineWith('TOTAL Rp 25.000'));
      expect(words.map((w) => w.text), ['TOTAL', 'Rp', '25.000']);
    });

    test('box kata berurutan, tidak tumpang tindih, dan di dalam baris', () {
      final words = strategy.split(lineWith('TOTAL Rp 25.000'));
      for (var i = 0; i < words.length; i++) {
        final current = words[i].boundingBox;
        expect(current.left, greaterThanOrEqualTo(box.left - 0.001));
        expect(current.right, lessThanOrEqualTo(box.right + 0.001));
        expect(current.top, box.top);
        expect(current.bottom, box.bottom);
        if (i > 0) {
          expect(
            current.left,
            greaterThanOrEqualTo(words[i - 1].boundingBox.right - 0.001),
            reason: 'kata ke-$i tidak boleh menimpa kata sebelumnya',
          );
        }
      }
    });

    test('kata terakhir berakhir di tepi kanan baris', () {
      final words = strategy.split(lineWith('Prednison Parasetamol'));
      expect(words.last.boundingBox.right, closeTo(box.right, 0.001));
    });

    test('kata berhuruf lebar mendapat box lebih lebar dari kata sempit', () {
      final words = strategy.split(lineWith('mmmmm ii'));
      expect(words, hasLength(2));
      final wide = words.first.boundingBox.width;
      final narrow = words.last.boundingBox.width;
      expect(wide, greaterThan(narrow));
    });

    test('baris spasi berlebih tetap menghasilkan kata yang benar', () {
      final words = strategy.split(lineWith('Rp   5O.OOO'));
      expect(words.map((w) => w.text), ['Rp', '5O.OOO']);
    });

    test('teks kosong tidak menghasilkan kata', () {
      expect(strategy.split(lineWith('   ')), isEmpty);
    });

    test('confidence baris diteruskan ke tiap kata', () {
      final words = strategy.split(lineWith('A4 USB3 50kg'));
      expect(words.every((w) => w.confidence == 0.9), isTrue);
    });
  });

  group('weightOf', () {
    test('huruf lebar lebih berat dari huruf sedang', () {
      expect(
        ProportionalWordBoxStrategy.weightOf('m'),
        greaterThan(ProportionalWordBoxStrategy.weightOf('a')),
      );
    });

    test('huruf sempit lebih ringan dari huruf sedang', () {
      expect(
        ProportionalWordBoxStrategy.weightOf('i'),
        lessThan(ProportionalWordBoxStrategy.weightOf('a')),
      );
    });
  });

  group('fillMissingWordBoxes', () {
    test('mengisi kata hanya untuk baris yang belum punya', () {
      const existing = OcrWord(
        text: 'TOTAL',
        boundingBox: Rect.fromLTRB(100, 50, 200, 70),
      );
      final page = OcrPage(
        blocks: [
          OcrBlock(
            text: 'a\nb',
            boundingBox: box,
            lines: [
              OcrLine(
                text: 'TOTAL',
                boundingBox: box,
                elements: const [existing],
              ),
              lineWith('TOTAL Rp 25.000'),
            ],
          ),
        ],
      );

      final filled = fillMissingWordBoxes(page);
      final lines = filled.blocks.single.lines;

      expect(lines[0].elements, hasLength(1));
      expect(lines[0].elements.single.boundingBox, existing.boundingBox);
      expect(lines[1].elements, hasLength(3));
    });

    test('tidak mengubah teks, sudut, maupun keyakinan baris', () {
      final page = OcrPage(
        blocks: [
          OcrBlock(
            text: 'TOTAL Rp',
            boundingBox: box,
            lines: [
              const OcrLine(
                text: 'TOTAL Rp',
                boundingBox: Rect.fromLTRB(100, 50, 500, 70),
                angle: 3.5,
                confidence: 0.72,
              ),
            ],
          ),
        ],
      );

      final result = fillMissingWordBoxes(page).blocks.single.lines.single;
      expect(result.text, 'TOTAL Rp');
      expect(result.angle, 3.5);
      expect(result.confidence, 0.72);
      expect(result.elements, hasLength(2));
    });
  });
}
