import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/ocr_service.dart';
import 'package:eye_lens/utils/image_dimension_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final degrees in [90, 180, 270]) {
    test(
      'rotation $degrees preserves image dimensions and pixel positions',
      () async {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 20, 10),
          ui.Paint()..color = const ui.Color(0xFFFFFFFF),
        );
        canvas.drawRect(
          const ui.Rect.fromLTWH(0, 0, 5, 5),
          ui.Paint()..color = const ui.Color(0xFF000000),
        );
        final picture = recorder.endRecording();
        final image = await picture.toImage(20, 10);
        final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        final result = await OcrPreprocessor.rotate(
          encoded!.buffer.asUint8List(),
          degrees,
        );
        final decoded = await decodeImageFromList(result);
        try {
          expect(decoded.width, degrees == 180 ? 20 : 10);
          expect(decoded.height, degrees == 180 ? 10 : 20);
          final data = await decoded.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final x = degrees == 270 ? 2 : decoded.width - 3;
          final y = degrees == 90 ? 2 : decoded.height - 3;
          expect(data!.getUint8((y * decoded.width + x) * 4), 0);
        } finally {
          decoded.dispose();
        }
      },
    );
  }

  test('batas resolusi online 2048 terpisah dari offline 1280', () {
    expect(OcrPreprocessor.maxOnlineOcrDimension, 2048);
    expect(OcrPreprocessor.maxOcrDimension, 1280);
  });

  test('citra online di bawah 2048 dikembalikan apa adanya', () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 100, 50),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 50);
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    final bytes = encoded!.buffer.asUint8List();

    final result = await OcrPreprocessor.downscaleForOnlineOcr(bytes);

    expect(identical(result, bytes), isTrue);
  });

  Future<Uint8List> pngImage(
    int width,
    int height, {
    bool opaque = true,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    void fill(double x, double y, double w, double h, int color) =>
        canvas.drawRect(
          ui.Rect.fromLTWH(x, y, w, h),
          ui.Paint()..color = ui.Color(color),
        );
    if (opaque) {
      fill(0, 0, width.toDouble(), height.toDouble(), 0xFFFFFFFF);
    }
    fill(0, 0, 100, 100, 0xFFFF0000);
    fill(width - 100.0, height - 100.0, 100, 100, 0xFF0000FF);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  // Lebar hasil 501 piksel: baris BMP-nya perlu bantalan.
  test('citra offline besar menjadi BMP dengan piksel yang sama', () async {
    final result = await OcrPreprocessor.downscaleForOcr(
      await pngImage(1002, 2560),
    );

    expect(result.sublist(0, 2), [0x42, 0x4D]);
    expect(
      ImageDimensionHelper.parseHeaderSize(result),
      const ui.Size(501, 1280),
    );

    final decoded = await decodeImageFromList(result);
    final data = await decoded.toByteData(format: ui.ImageByteFormat.rawRgba);
    List<int> pixel(int x, int y) =>
        data!.buffer.asUint8List((y * decoded.width + x) * 4, 4);
    try {
      expect(decoded.width, 501);
      expect(decoded.height, 1280);
      expect(pixel(10, 10), [255, 0, 0, 255]);
      expect(pixel(250, 640), [255, 255, 255, 255]);
      expect(pixel(490, 1270), [0, 0, 255, 255]);
    } finally {
      decoded.dispose();
    }
  });

  test('citra offline yang tembus pandang tetap PNG', () async {
    final result = await OcrPreprocessor.downscaleForOcr(
      await pngImage(1002, 2560, opaque: false),
    );

    expect(result.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
  });

  test('orphan cleanup removes only OCR-prefixed files', () async {
    final directory = await Directory.systemTemp.createTemp('eyelens_cleanup_');
    // The fallback system temp directory is searched by the service.
    final orphan = File(
      '${Directory.systemTemp.path}/ocr_ephemeral_stage6.jpg',
    );
    final keep = File('${directory.path}/keep.txt');
    try {
      await orphan.writeAsString('temporary');
      await keep.writeAsString('keep');
      await OcrService.purgeOrphanedCache();
      expect(await orphan.exists(), isFalse);
      expect(await keep.exists(), isTrue);
    } finally {
      if (await orphan.exists()) await orphan.delete();
      if (await keep.exists()) await keep.delete();
      await directory.delete();
    }
  });
}
