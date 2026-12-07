import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final text in [
    'Rizky Fatimah Nabila',
    'Prednison Parasetamol',
    'INDONES1A d1ter1ma k0mputer',
    'Rp 5O.OOO 14:OO O8123456789O',
    'terirna clalam welcom',
    'A4 USB3 50kg',
  ]) {
    test('service preserves engine characters: $text', () async {
      const box = Rect.fromLTWH(10, 10, 300, 20);
      final page = OcrPage(
        blocks: [
          OcrBlock(
            text: text,
            boundingBox: box,
            lines: [
              OcrLine(text: text, boundingBox: box, angle: 0, confidence: .9),
            ],
          ),
        ],
      );
      final result = await OcrService.buildOcrResult(
        recognizedText: page,
        imageSize: const Size(1000, 1000),
      );
      expect(result.fullText, text);
      expect(result.elements.single.text, text);
      expect(result.documentData!.rawText, text);
      expect(result.rawLines.single.text, text);
    });
  }
}
