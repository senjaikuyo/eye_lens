import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/services/ocr/gemini_ocr_api_service.dart';
import 'package:eye_lens/services/ocr/lens_selection_helper.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/ocr_service.dart';

class _FakeEngine implements OcrEngine {
  @override
  Future<OcrPage> recognize(String tempFilePath) async => OcrPage.empty;

  @override
  Future<void> dispose() async {}
}

/// Header PNG minimal 1000x2000; ImageDimensionHelper membaca dimensinya
/// dari header tanpa decode raster.
Uint8List _pngHeader(int width, int height) {
  final bytes = Uint8List(33);
  bytes.setAll(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  bytes.setAll(8, [0, 0, 0, 13]);
  bytes.setAll(12, 'IHDR'.codeUnits);
  bytes.buffer.asByteData().setUint32(16, width);
  bytes.buffer.asByteData().setUint32(20, height);
  return bytes;
}

void main() {
  group('processImageWithGemini koordinat', () {
    test('box 0-1000 dipetakan ke piksel gambar preview', () async {
      final service = OcrService(engine: _FakeEngine());
      final result = await service.processImageWithGemini(
        _pngHeader(1000, 2000),
        const GeminiOcrResult(
          text: '15\nMCDERMOTT',
          lines: [
            GeminiOcrLine(text: '15', box: [520, 344, 644, 620]),
            GeminiOcrLine(text: 'MCDERMOTT', box: [805, 358, 830, 603]),
          ],
        ),
      );

      expect(result.rawLines, hasLength(2));
      final first = result.rawLines.first.boundingBox;
      expect(first.left, closeTo(344, 0.1));
      expect(first.top, closeTo(1040, 0.1));
      expect(first.right, closeTo(620, 0.1));
      expect(first.bottom, closeTo(1288, 0.1));

      final second = result.rawLines.last.boundingBox;
      expect(second.top, closeTo(1610, 0.1));
      expect(second.bottom, closeTo(1660, 0.1));
    });

    test('baris tanpa kotak memakai tumpuk rata, teks tetap ada', () async {
      final service = OcrService(engine: _FakeEngine());
      final result = await service.processImageWithGemini(
        _pngHeader(1000, 2000),
        const GeminiOcrResult(
          text: 'Satu\nDua',
          lines: [
            GeminiOcrLine(text: 'Satu', box: [100, 100, 150, 500]),
            GeminiOcrLine(text: 'Dua'),
          ],
        ),
      );

      expect(result.rawLines.map((line) => line.text), ['Satu', 'Dua']);
      // Baris pertama tetap kotak asli, baris kedua fallback tumpuk rata.
      expect(result.rawLines.first.boundingBox.top, closeTo(200, 0.1));
      expect(result.rawLines.last.boundingBox.top, closeTo(1000, 0.1));
      expect(result.rawLines.last.boundingBox.width, closeTo(1000, 0.1));
    });

    test('respons lama tanpa lines tetap jalan dari teks polos', () async {
      final service = OcrService(engine: _FakeEngine());
      final result = await service.processImageWithGemini(
        _pngHeader(1000, 2000),
        const GeminiOcrResult(text: 'Satu\nDua'),
      );

      expect(result.rawLines.map((line) => line.text), ['Satu', 'Dua']);
    });

    test('select Lens memilih kata dari kotak asli', () async {
      final service = OcrService(engine: _FakeEngine());
      final result = await service.processImageWithGemini(
        _pngHeader(1000, 2000),
        const GeminiOcrResult(
          text: 'MILLION WORKHOURS\nMCDERMOTT',
          lines: [
            GeminiOcrLine(text: 'MILLION WORKHOURS', box: [634, 225, 677, 737]),
            GeminiOcrLine(text: 'MCDERMOTT', box: [805, 358, 830, 603]),
          ],
        ),
      );

      // Bingkai select hanya mencakup baris MCDERMOTT di gambar.
      final selected = LensSelectionHelper.selectTextInCrop(
        rawLines: result.rawLines,
        imageCropRect: const Rect.fromLTRB(300, 1580, 700, 1700),
        originalImageSize: const Size(1000, 2000),
      );
      expect(selected.text, contains('MCDERMOTT'));
      expect(selected.text, isNot(contains('MILLION')));
    });
  });
}
