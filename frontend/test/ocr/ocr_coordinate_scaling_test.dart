import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/orientation/orientation_transform.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Memastikan koordinat hasil OCR pada citra diperkecil kembali tepat ke ruang
/// citra asli, sehingga overlay dan pemilihan kata tidak meleset.
void main() {
  OcrResult resultAt(Size size) => OcrResult(
    fullText: 'TOTAL Rp',
    elements: const [
      OcrElement(
        id: 'elem_0',
        text: 'TOTAL Rp',
        boundingBox: Rect.fromLTRB(100, 50, 300, 70),
      ),
    ],
    imageSize: size,
    rawLinesCount: 1,
    rawLines: const [
      OcrLineData(
        text: 'TOTAL Rp',
        boundingBox: Rect.fromLTRB(100, 50, 300, 70),
        elements: [
          OcrWordData(
            text: 'TOTAL',
            boundingBox: Rect.fromLTRB(100, 50, 200, 70),
          ),
        ],
      ),
    ],
  );

  test('skala 1 mengembalikan hasil apa adanya', () {
    const size = Size(1000, 800);
    final result = resultAt(size);
    final scaled = OrientationTransform.scaleResultToOriginal(
      result,
      size,
      size,
    );
    expect(identical(scaled, result), isTrue);
  });

  test('koordinat diskalakan ke ukuran asli', () {
    const recognized = Size(800, 600);
    const original = Size(1600, 1200); // skala 2x
    final result = resultAt(recognized);

    final scaled = OrientationTransform.scaleResultToOriginal(
      result,
      original,
      recognized,
    );

    expect(scaled.imageSize, original);
    expect(scaled.rawLines.single.boundingBox, const Rect.fromLTRB(200, 100, 600, 140));
    expect(
      scaled.rawLines.single.elements.single.boundingBox,
      const Rect.fromLTRB(200, 100, 400, 140),
    );
    expect(
      scaled.elements.single.boundingBox,
      const Rect.fromLTRB(200, 100, 600, 140),
    );
  });

  test('teks, confidence, dan jumlah baris tidak berubah', () {
    const recognized = Size(400, 300);
    const original = Size(1200, 900);
    final result = resultAt(recognized);

    final scaled = OrientationTransform.scaleResultToOriginal(
      result,
      original,
      recognized,
    );

    expect(scaled.fullText, 'TOTAL Rp');
    expect(scaled.rawLinesCount, 1);
    expect(scaled.rawLines.single.text, 'TOTAL Rp');
    expect(scaled.rawLines.single.elements.single.text, 'TOTAL');
    expect(scaled.elements.single.text, 'TOTAL Rp');
  });

  test('ukuran hasil tidak sah membuat hasil tidak diubah', () {
    const original = Size(1600, 1200);
    final result = resultAt(const Size(800, 600));
    final scaled = OrientationTransform.scaleResultToOriginal(
      result,
      original,
      Size.zero,
    );
    expect(identical(scaled, result), isTrue);
  });

  test('skala non-uniform diterapkan per sumbu', () {
    const recognized = Size(800, 300);
    const original = Size(1600, 600); // 2x horizontal, 2x vertikal
    final result = resultAt(recognized);
    final scaled = OrientationTransform.scaleResultToOriginal(
      result,
      original,
      recognized,
    );
    expect(
      scaled.rawLines.single.boundingBox,
      const Rect.fromLTRB(200, 100, 600, 140),
    );
  });
}
