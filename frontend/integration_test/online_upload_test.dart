import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';

/// JPEG kualitas 95 berderau, mirip foto kamera.
Future<Uint8List> _photo(int width, int height, {int noise = 30}) async {
  final random = math.Random(1);
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < pixels.length; i += 4) {
    final value = 200 + random.nextInt(noise);
    pixels.setRange(i, i + 4, [value, value, value, 255]);
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  final image = await done.future;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return FlutterImageCompress.compressWithList(
    png!.buffer.asUint8List(),
    minWidth: width,
    minHeight: height,
    quality: 95,
  );
}

/// Menyisipkan segmen EXIF yang hanya berisi tag Orientation.
Uint8List _withOrientation(Uint8List jpeg, int orientation) =>
    Uint8List.fromList([
      0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x22, //
      0x45, 0x78, 0x69, 0x66, 0x00, 0x00,
      0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08,
      0x00, 0x01, 0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01,
      0x00, orientation, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
      ...jpeg.sublist(2),
    ]);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> check(Uint8List input, int width, int height) async {
    final output = await OcrPreprocessor.downscaleForOnlineOcr(input);
    final image = await decodeImageFromList(output);
    debugPrint(
      'UNGGAH ${input.length ~/ 1024} KB -> ${output.length ~/ 1024} KB, '
      '${image.width}x${image.height}',
    );
    expect((image.width, image.height), (width, height));
    expect(output.length, lessThan(input.length));
    image.dispose();
  }

  testWidgets('foto dikompres tanpa mengubah resolusi', (tester) async {
    await tester.runAsync(() async {
      await check(await _photo(1080, 1920), 1080, 1920);
      await check(await _photo(1920, 1080), 1920, 1080);
    });
  });

  // Di bawah batas unggah: dulu dikirim utuh, sekarang ikut diperkecil.
  testWidgets('foto kecil tetap diperkecil berkasnya', (tester) async {
    await tester.runAsync(() async {
      final input = await _photo(1080, 1920, noise: 12);
      expect(input.length, lessThan(OcrPreprocessor.maxOnlineUploadBytes));
      await check(input, 1080, 1920);
    });
  });

  testWidgets('foto dengan EXIF diputar ke posisi tampil', (tester) async {
    await tester.runAsync(() async {
      final rotated = _withOrientation(await _photo(1920, 1080), 6);
      await check(rotated, 1080, 1920);
    });
  });

  testWidgets('foto terlalu besar tetap dibatasi 2048', (tester) async {
    await tester.runAsync(() async {
      await check(await _photo(3000, 4000), 1536, 2048);
    });
  });
}
