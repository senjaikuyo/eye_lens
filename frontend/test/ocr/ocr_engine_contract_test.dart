import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/engines/word_box_splitter.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';

/// Memastikan halaman dari mesin mana pun memenuhi kontrak yang sama, sehingga
/// pipeline di hilir tidak perlu tahu mesin mana yang dipakai.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const imageSize = Size(1000, 1400);
  const lineBox = Rect.fromLTRB(120, 300, 880, 340);

  /// Halaman gaya PP-OCR: hanya batas baris, dengan kotak karakter opsional.
  OcrPage paddleStylePage({List<OcrCharacter> characters = const []}) => OcrPage(
    blocks: [
      OcrBlock(
        text: 'TOTAL Rp 25.000',
        boundingBox: lineBox,
        lines: [
          OcrLine(
            text: 'TOTAL Rp 25.000',
            boundingBox: lineBox,
            angle: 0,
            confidence: 0.93,
            characters: characters,
          ),
        ],
      ),
    ],
  );

  /// Halaman gaya ML Kit: batas kata sudah tersedia.
  OcrPage mlKitStylePage() => OcrPage(
    blocks: [
      OcrBlock(
        text: 'TOTAL Rp 25.000',
        boundingBox: lineBox,
        lines: [
          OcrLine(
            text: 'TOTAL Rp 25.000',
            boundingBox: lineBox,
            angle: 0,
            confidence: 0.93,
            elements: const [
              OcrWord(text: 'TOTAL', boundingBox: Rect.fromLTRB(120, 300, 260, 340)),
              OcrWord(text: 'Rp', boundingBox: Rect.fromLTRB(270, 300, 310, 340)),
              OcrWord(
                text: '25.000',
                boundingBox: Rect.fromLTRB(320, 300, 480, 340),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  /// Pemeriksaan kontrak yang berlaku untuk semua mesin.
  void expectContract(OcrResult result) {
    expect(result.fullText.trim(), isNotEmpty, reason: 'teks tidak boleh kosong');

    for (final line in result.rawLines) {
      expect(
        line.boundingBox.left,
        greaterThanOrEqualTo(0),
        reason: 'kotak harus berada di dalam citra',
      );
      expect(line.boundingBox.top, greaterThanOrEqualTo(0));
      expect(line.boundingBox.right, greaterThanOrEqualTo(line.boundingBox.left));
      expect(
        line.boundingBox.bottom,
        greaterThanOrEqualTo(line.boundingBox.top),
      );

      final confidence = line.confidence;
      if (confidence != null) {
        expect(confidence, inInclusiveRange(0.0, 1.0));
      }

      for (final word in line.elements) {
        expect(word.text.trim(), isNotEmpty);
        expect(
          word.boundingBox.width,
          greaterThanOrEqualTo(0),
          reason: 'lebar kata tidak boleh negatif',
        );
      }
    }
  }

  test('halaman bergaya PP-OCR memenuhi kontrak setelah kata diisi', () async {
    final page = fillMissingWordBoxes(paddleStylePage());
    final result = await OcrService.buildOcrResult(
      recognizedText: page,
      imageSize: imageSize,
    );

    expectContract(result);
    expect(result.rawLines.single.elements, hasLength(3));
    expect(
      result.rawLines.single.elements.map((w) => w.text),
      ['TOTAL', 'Rp', '25.000'],
    );
  });

  test('halaman bergaya ML Kit memenuhi kontrak tanpa diubah', () async {
    final page = fillMissingWordBoxes(mlKitStylePage());
    final result = await OcrService.buildOcrResult(
      recognizedText: page,
      imageSize: imageSize,
    );

    expectContract(result);
    expect(result.rawLines.single.elements, hasLength(3));
    expect(
      result.rawLines.single.elements.first.boundingBox,
      const Rect.fromLTRB(120, 300, 260, 340),
      reason: 'kotak kata asli tidak boleh ditimpa',
    );
  });

  test('kotak karakter menghasilkan batas kata yang presisi', () async {
    // Karakter "TOTAL Rp 25.000" dengan lebar tidak seragam.
    const glyphWidths = <String, double>{
      'T': 26, 'O': 30, 'A': 26, 'L': 22, 'R': 24, 'p': 24,
      '2': 22, '5': 22, '.': 10, '0': 22,
    };
    const characters = <String>[
      'T', 'O', 'T', 'A', 'L', 'R', 'p', '2', '5', '.', '0', '0', '0',
    ];
    var x = 120.0;
    final boxes = <OcrCharacter>[];
    for (final character in characters) {
      final width = glyphWidths[character] ?? 22.0;
      boxes.add(
        OcrCharacter(
          text: character,
          boundingBox: Rect.fromLTRB(x, 300, x + width, 340),
          confidence: 0.9,
        ),
      );
      x += width;
    }

    final page = fillMissingWordBoxes(paddleStylePage(characters: boxes));
    final words = page.blocks.single.lines.single.elements;

    expect(words.map((w) => w.text), ['TOTAL', 'Rp', '25.000']);
    // Batas kata pertama jatuh tepat setelah huruf L terakhir, bukan hasil
    // pembagian rata lebar baris.
    expect(words.first.boundingBox.left, closeTo(120, 0.01));
    expect(words.first.boundingBox.right, closeTo(120 + 26 + 30 + 26 + 26 + 22, 0.01));
    expect(words.last.boundingBox.right, closeTo(x, 0.01));
  });

  test('kotak karakter yang tidak sepadan diabaikan dan diganti perkiraan', () async {
    // Hanya dua karakter untuk teks tiga kata: data tidak lengkap.
    final page = fillMissingWordBoxes(
      paddleStylePage(
        characters: const [
          OcrCharacter(text: 'T', boundingBox: Rect.fromLTRB(120, 300, 146, 340)),
          OcrCharacter(text: 'O', boundingBox: Rect.fromLTRB(146, 300, 176, 340)),
        ],
      ),
    );
    final words = page.blocks.single.lines.single.elements;

    expect(words, hasLength(3));
    expect(words.map((w) => w.text), ['TOTAL', 'Rp', '25.000']);
  });
}
