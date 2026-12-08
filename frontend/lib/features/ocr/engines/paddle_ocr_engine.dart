import 'dart:math' as math;
import 'dart:ui';

import 'package:mobile_ocr/mobile_ocr_plugin.dart';
import 'package:mobile_ocr/models/text_block.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/services/ocr_model_bootstrap.dart';

/// Mesin OCR open-source berbasis PaddleOCR PP-OCRv5.
///
/// Berjalan sepenuhnya di perangkat melalui ONNX Runtime, tanpa jaringan saat
/// inferensi. Model PP-OCRv5 ikut dibundel di APK lalu disalin ke cache plugin
/// saat pertama kali dipakai.
///
/// Detektor mengembalikan satu kotak per baris, tetapi pengenal juga melaporkan
/// kotak per karakter. Kotak karakter itu dipakai untuk menyusun batas kata
/// secara presisi, menggantikan perkiraan lebar karakter.
class PaddleOcrEngine implements OcrEngine, TextRegionOcrEngine {
  final MobileOcr _ocr;
  bool _modelsReady = false;
  Future<void>? _preparingFuture;

  PaddleOcrEngine({MobileOcr? ocr}) : _ocr = ocr ?? MobileOcr();

  /// Memastikan model tersedia di cache perangkat.
  ///
  /// Model bawaan disalin lebih dulu agar plugin tidak perlu mengunduh apa pun.
  /// Aman dipanggil berulang secara paralel; inisialisasi hanya berjalan sekali.
  Future<void> ensureModels() async {
    if (_modelsReady) return;
    final inFlight = _preparingFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final future = () async {
      await OcrModelBootstrap.ensureInstalled();
      await _ocr.prepareModels();
      _modelsReady = true;
    }();
    _preparingFuture = future;
    try {
      await future;
    } finally {
      if (identical(_preparingFuture, future)) {
        _preparingFuture = null;
      }
    }
  }

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    await ensureModels();
    final result = await _ocr.detectText(
      imagePath: tempFilePath,
      includeAllConfidenceScores: true,
    );
    return toPage(result);
  }

  @override
  Future<List<Rect>> detectRegions(String tempFilePath) async {
    await ensureModels();
    final result = await _ocr.detectTextRegions(imagePath: tempFilePath);
    return result.regions
        .map((region) => region.boundingBox)
        .where((box) => !box.isEmpty)
        .toList(growable: false);
  }

  /// Menerjemahkan hasil plugin ke kontrak netral.
  ///
  /// Setiap blok plugin menjadi satu baris: detektor PP-OCR memang bekerja
  /// per baris, sedangkan pemecahan menjadi kata dilakukan di lapisan
  /// [fillMissingWordBoxes] memakai kotak karakter yang tersedia di sini.
  static OcrPage toPage(TextDetectionResult result) {
    final blocks = <OcrBlock>[];
    for (final block in result.blocks) {
      if (block.text.trim().isEmpty) continue;
      final bounds = block.boundingBox;
      if (bounds.isEmpty) continue;

      blocks.add(
        OcrBlock(
          text: block.text,
          boundingBox: bounds,
          lines: [
            OcrLine(
              text: block.text,
              boundingBox: bounds,
              angle: _angleFromQuad(block.points),
              confidence: block.confidence,
              characters: _charactersOf(block),
            ),
          ],
        ),
      );
    }
    return OcrPage(blocks: blocks);
  }

  static List<OcrCharacter> _charactersOf(TextBlock block) {
    if (block.characters.isEmpty) return const [];
    final characters = <OcrCharacter>[];
    for (final character in block.characters) {
      final bounds = character.boundingBox;
      if (character.text.isEmpty || bounds.isEmpty) continue;
      characters.add(
        OcrCharacter(
          text: character.text,
          boundingBox: bounds,
          confidence: character.confidence,
        ),
      );
    }
    return characters;
  }

  /// Kemiringan baris dihitung dari sisi atas poligon.
  ///
  /// Mengembalikan null bila poligon tidak lengkap, sehingga konsumen memakai
  /// perkiraan geometri seperti sebelumnya.
  static double? _angleFromQuad(List<Offset> points) {
    if (points.length < 4) return null;
    final topLeft = points[0];
    final topRight = points[1];
    final dx = topRight.dx - topLeft.dx;
    final dy = topRight.dy - topLeft.dy;
    if (dx == 0 && dy == 0) return null;
    final degrees = math.atan2(dy, dx) * 180 / math.pi;
    if (!degrees.isFinite) return null;
    return degrees;
  }

  @override
  Future<void> dispose() async {
    // Plugin tidak menyimpan sumber daya native jangka panjang; model dibaca
    // per permintaan dan runtime dilepas oleh lapisan native.
  }
}
