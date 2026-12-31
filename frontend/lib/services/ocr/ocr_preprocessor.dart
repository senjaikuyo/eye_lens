import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'package:eye_lens/utils/image_dimension_helper.dart';

/// Penyiapan citra sebelum masuk mesin OCR.
class OcrPreprocessor {
  const OcrPreprocessor._();

  /// Sisi terpanjang maksimum citra yang dikirim ke mesin OCR.
  ///
  /// Detektor PP-OCR menormalkan input ke bawah 960 px, sedangkan ML Kit lama
  /// juga tidak butuh lebih. Citra 12 MP hanya membebani memori dan waktu
  /// tanpa menambah akurasi, jadi diperkecil lebih dulu di sisi aplikasi.
  static const int maxOcrDimension = 1280;

  /// Sisi terpanjang maksimum citra untuk OCR online (Gemini).
  ///
  /// Terpisah dari [maxOcrDimension] jalur offline: model online membaca
  /// teks kecil lebih baik pada resolusi lebih tinggi, jadi batasnya 2048
  /// dan jalur offline tetap 1280.
  static const int maxOnlineOcrDimension = 2048;

  /// Ukuran maksimum unggahan OCR online. Dijaga di bawah 1 MB, batas
  /// bawaan nginx, termasuk ruang untuk pembungkus multipart.
  static const int maxOnlineUploadBytes = 900 * 1024;

  /// Kualitas JPEG foto yang diunggah. Resolusi tidak dikurangi, hanya
  /// berkasnya yang diperkecil supaya unggahan lebih cepat.
  static const int onlineJpegQuality = 80;

  /// Siapkan citra untuk OCR online: sisi terpanjang paling besar
  /// [maxOnlineOcrDimension], dan JPEG dikodekan ulang pada
  /// [onlineJpegQuality] dengan ukuran diupayakan tidak melebihi
  /// [maxOnlineUploadBytes]. Citra yang sudah memenuhi batas dikembalikan apa
  /// adanya bila bukan JPEG, tercermin menurut EXIF, atau hasil kompresinya
  /// tidak lebih kecil.
  static Future<Uint8List> downscaleForOnlineOcr(Uint8List bytes) async {
    final size = await ImageDimensionHelper.getImageSize(bytes);
    final longest = math.max(size.width, size.height);
    if (longest <= 0) return bytes;

    final fitsDimension = longest <= maxOnlineOcrDimension;
    final fitsUpload = fitsDimension && bytes.length <= maxOnlineUploadBytes;
    final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    // Kompresor hanya memutar menurut EXIF, tidak mencerminkan.
    final mirrored = const [
      2,
      4,
      5,
      7,
    ].contains(ImageDimensionHelper.getExifOrientation(bytes));
    if (fitsUpload && (!isJpeg || mirrored)) return bytes;

    // Batas yang sama untuk lebar dan tinggi (sisi pendek target), supaya
    // hasilnya tidak bergantung pada rotasi EXIF.
    final scale = fitsDimension ? 1.0 : maxOnlineOcrDimension / longest;
    final shortSide = math.max(
      1,
      (math.min(size.width, size.height) * scale).round(),
    );

    var result = bytes;
    try {
      for (final quality in const [onlineJpegQuality, 70, 55]) {
        result = await FlutterImageCompress.compressWithList(
          bytes,
          minWidth: shortSide,
          minHeight: shortSide,
          quality: quality,
          format: CompressFormat.jpeg,
          keepExif: false,
        );
        if (result.length <= maxOnlineUploadBytes) break;
      }
    } catch (_) {
      // Foto asli masih layak kirim; hanya kehilangan penghematan.
      if (fitsUpload) return bytes;
      rethrow;
    }
    if (fitsUpload && result.length >= bytes.length) return bytes;
    return result;
  }

  /// Perkecil citra bila sisi terpanjangnya melebihi [maxOcrDimension], dan
  /// terapkan tag EXIF Orientation (2..8) ke piksel bila ada agar ruang
  /// koordinat OCR selalu konsisten dengan tampilan pratinjau.
  ///
  /// Mengembalikan [bytes] apa adanya bila sudah cukup kecil dan tidak memiliki
  /// transformasi EXIF, sehingga citra normal tidak dikodekan ulang.
  static Future<Uint8List> downscaleForOcr(Uint8List bytes) async {
    final exifOrientation = ImageDimensionHelper.getExifOrientation(bytes);
    final hasExifTransform =
        exifOrientation != null && exifOrientation >= 2 && exifOrientation <= 8;

    // Subsample langsung saat decode jika ukuran header melebihi batas agar
    // foto 12â€“48 MP tidak membengkak di RAM (48â€“192 MB RGBA mentah).
    final headerSize = ImageDimensionHelper.parseHeaderSize(bytes);
    if (headerSize != null) {
      final headerLongest = math.max(headerSize.width, headerSize.height);
      if (headerLongest <= maxOcrDimension && !hasExifTransform) {
        return bytes;
      }
      if (headerLongest > maxOcrDimension) {
        ui.Codec? codec;
        ui.FrameInfo? frame;
        try {
          final scale = maxOcrDimension / headerLongest;
          final targetW = math.max(1, (headerSize.width * scale).round());
          final targetH = math.max(1, (headerSize.height * scale).round());
          codec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: targetW,
            targetHeight: targetH,
          );
          frame = await codec.getNextFrame();
          final encoded = await _encodeForEngine(frame.image);
          if (encoded != null) return encoded;
        } catch (_) {
          // Lanjut ke jalur fallback decode standar di bawah.
        } finally {
          frame?.image.dispose();
          codec?.dispose();
        }
      }
    }

    final ui.Image decoded;
    try {
      decoded = await decodeImageFromList(bytes);
    } catch (_) {
      return bytes;
    }

    final longest = math.max(decoded.width, decoded.height);
    if (longest <= maxOcrDimension && !hasExifTransform) {
      decoded.dispose();
      return bytes;
    }

    ui.Picture? picture;
    ui.Image? resized;
    try {
      final scale = longest > maxOcrDimension ? maxOcrDimension / longest : 1.0;
      final targetWidth = math.max(1, (decoded.width * scale).round());
      final targetHeight = math.max(1, (decoded.height * scale).round());

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        decoded,
        Rect.fromLTWH(
          0,
          0,
          decoded.width.toDouble(),
          decoded.height.toDouble(),
        ),
        Rect.fromLTWH(0, 0, targetWidth.toDouble(), targetHeight.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      picture = recorder.endRecording();
      resized = await picture.toImage(targetWidth, targetHeight);

      return await _encodeForEngine(resized) ?? bytes;
    } finally {
      resized?.dispose();
      picture?.dispose();
      decoded.dispose();
    }
  }

  /// Mengodekan citra untuk mesin OCR sebagai BMP 24-bit: pikselnya sama
  /// dengan PNG, tetapi tanpa waktu kompresi. Citra yang punya bagian tembus
  /// pandang tetap PNG.
  static Future<Uint8List?> _encodeForEngine(ui.Image image) async {
    final raw = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (raw != null) {
      final bmp = _encodeBmp(
        raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
        image.width,
        image.height,
      );
      if (bmp != null) return bmp;
    }
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  }

  /// Null bila ada piksel yang tidak sepenuhnya pekat.
  static Uint8List? _encodeBmp(Uint8List rgba, int width, int height) {
    const headerSize = 54;
    // Setiap baris BMP dibulatkan ke kelipatan 4 byte.
    final rowSize = (width * 3 + 3) & ~3;
    final bmp = Uint8List(headerSize + rowSize * height);
    bmp[0] = 0x42; // 'B'
    bmp[1] = 0x4D; // 'M'
    ByteData.sublistView(bmp, 0, headerSize)
      ..setUint32(2, bmp.length, Endian.little)
      ..setUint32(10, headerSize, Endian.little)
      ..setUint32(14, 40, Endian.little)
      ..setInt32(18, width, Endian.little)
      ..setInt32(22, height, Endian.little)
      ..setUint16(26, 1, Endian.little)
      ..setUint16(28, 24, Endian.little)
      ..setUint32(34, rowSize * height, Endian.little);

    var source = 0;
    for (var y = 0; y < height; y++) {
      // BMP menyimpan baris dari bawah ke atas, warna berurutan BGR.
      var target = headerSize + (height - 1 - y) * rowSize;
      for (var x = 0; x < width; x++) {
        if (rgba[source + 3] != 255) return null;
        bmp[target] = rgba[source + 2];
        bmp[target + 1] = rgba[source + 1];
        bmp[target + 2] = rgba[source];
        target += 3;
        source += 4;
      }
    }
    return bmp;
  }

  static Future<Uint8List> rotate(Uint8List bytes, int degrees) async {
    if (![90, 180, 270].contains(degrees)) {
      throw ArgumentError.value(degrees, 'degrees');
    }
    final base = await decodeImageFromList(bytes);
    ui.Picture? picture;
    ui.Image? rotated;
    try {
      final width = degrees == 180 ? base.width : base.height;
      final height = degrees == 180 ? base.height : base.width;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      switch (degrees) {
        case 90:
          canvas.translate(width.toDouble(), 0);
        case 180:
          canvas.translate(width.toDouble(), height.toDouble());
        case 270:
          canvas.translate(0, height.toDouble());
      }
      canvas.rotate(degrees * math.pi / 180);
      canvas.drawImage(base, ui.Offset.zero, ui.Paint());
      picture = recorder.endRecording();
      rotated = await picture.toImage(width, height);
      final data = await rotated.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Cannot encode rotated image');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      rotated?.dispose();
      picture?.dispose();
      base.dispose();
    }
  }
}
