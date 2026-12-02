import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';

/// Mesin OCR bawaan memakai Google ML Kit Text Recognition v2.
///
/// Mesin ini memberi batas per blok, baris, kata, dan simbol beserta sudut
/// serta keyakinan, sehingga menjadi acuan perilaku bagi mesin lain.
class MlKitOcrEngine implements OcrEngine {
  final TextRecognizer _textRecognizer;

  MlKitOcrEngine({TextRecognitionScript script = TextRecognitionScript.latin})
    : _textRecognizer = TextRecognizer(script: script);

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    final inputImage = InputImage.fromFilePath(tempFilePath);
    final recognizedText = await _textRecognizer.processImage(inputImage);
    return toPage(recognizedText);
  }

  /// Menerjemahkan struktur ML Kit ke kontrak netral.
  @visibleForTesting
  static OcrPage toPage(RecognizedText recognizedText) {
    final List<OcrBlock> blocks = [];
    for (final block in recognizedText.blocks) {
      final List<OcrLine> lines = [];
      for (final line in block.lines) {
        if (line.text.trim().isEmpty) continue;

        final List<OcrWord> words = [];
        for (final element in line.elements) {
          if (element.text.trim().isEmpty) continue;
          words.add(
            OcrWord(
              text: element.text,
              boundingBox: element.boundingBox,
              confidence: element.confidence,
            ),
          );
        }

        lines.add(
          OcrLine(
            text: line.text,
            boundingBox: line.boundingBox,
            angle: line.angle,
            confidence: line.confidence,
            elements: words,
          ),
        );
      }

      if (lines.isEmpty) continue;
      blocks.add(
        OcrBlock(
          text: block.text,
          boundingBox: block.boundingBox,
          lines: lines,
        ),
      );
    }
    return OcrPage(blocks: blocks);
  }

  @override
  Future<void> dispose() async {
    await _textRecognizer.close();
  }
}
