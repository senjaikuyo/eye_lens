import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:eye_lens/services/ocr/ocr_engine.dart';

/// Satu baris berdiri dari OCR online: teks dan kotaknya (piksel gambar asli).
typedef StandingLine = ({String text, Rect box});

/// Menentukan arah foto miring pada mode online.
///
/// Gemini tidak mengirim sudut, jadi mesin offline diminta membaca sebagian
/// satu baris saja. Membaca seluruh foto, atau baris panjang secara utuh,
/// membuat mode online jauh lebih lama. Potongan diputar 90 derajat: bila cocok dengan bacaan Gemini dan
/// hurufnya urut kiri ke kanan, koreksinya 90; bila urutannya terbalik
/// (dibalik classifier mesin OCR), koreksinya 270. Bila tidak terbaca sama
/// sekali, potongan diputar ke arah sebaliknya lalu dibaca ulang.
class SidewaysDirectionProbe {
  const SidewaysDirectionProbe._();

  /// Jumlah baris terpanjang yang dicoba sebelum menyerah.
  static const int _maxLines = 2;

  /// Bagian minimum hasil baca yang cocok agar potongan dianggap terbaca.
  static const double _minSimilarity = 0.6;

  /// Pasangan huruf minimum agar kecocokan tidak terjadi karena kebetulan.
  static const int _minPairs = 4;

  /// Panjang potongan paling banyak sekian kali tebal baris. Waktu baca naik
  /// mengikuti panjang potongan, sedangkan arah cukup terlihat dari sebagian.
  static const double _maxLengthRatio = 8;

  static const double _stripHeight = 128;
  static const double _maxStripWidth = 960;
  static const Duration _timeout = Duration(seconds: 5);

  /// Rotasi koreksi 90 atau 270; 0 bila arahnya tidak bisa dipastikan.
  static Future<int> detect({
    required Uint8List imageBytes,
    required List<StandingLine> lines,
    required Future<OcrPage> Function(Uint8List pngBytes) recognize,
  }) async {
    try {
      return await _detect(imageBytes, lines, recognize).timeout(_timeout);
    } catch (e) {
      debugPrint('[OcrService] Cek arah foto miring gagal: ${e.runtimeType}');
      return 0;
    }
  }

  static Future<int> _detect(
    Uint8List imageBytes,
    List<StandingLine> lines,
    Future<OcrPage> Function(Uint8List pngBytes) recognize,
  ) async {
    final longestFirst = [...lines]
      ..sort((a, b) => b.text.length.compareTo(a.text.length));
    final image = await decodeImageFromList(imageBytes);
    try {
      for (final line in longestFirst.take(_maxLines)) {
        for (final degrees in const [90, 270]) {
          final strip = await _rotatedStrip(image, line.box, degrees);
          final read = _matchingLine(await recognize(strip), line.text);
          if (read == null) continue;
          return _readsRightToLeft(read) ? 360 - degrees : degrees;
        }
      }
      return 0;
    } finally {
      image.dispose();
    }
  }

  /// Ujung atas [box] beserta sedikit sekitarnya, diputar jadi mendatar.
  static Future<Uint8List> _rotatedStrip(
    ui.Image image,
    Rect box,
    int degrees,
  ) async {
    final part = Rect.fromLTWH(
      box.left,
      box.top,
      box.width,
      math.min(box.height, box.width * _maxLengthRatio),
    );
    // Kotak Gemini bisa meleset sedikit, jadi diberi jarak tepi.
    final source = part
        .inflate(part.shortestSide * 0.35)
        .intersect(
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        );
    final scale = [
      2.0,
      _stripHeight / source.width,
      _maxStripWidth / source.height,
    ].reduce(math.min);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    if (degrees == 90) {
      canvas.translate(source.height, 0);
    } else {
      canvas.translate(0, source.width);
    }
    canvas
      ..rotate(degrees * math.pi / 180)
      ..drawImageRect(
        image,
        source,
        Offset.zero & source.size,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );

    final picture = recorder.endRecording();
    ui.Image? strip;
    try {
      strip = await picture.toImage(
        math.max(1, (source.height * scale).round()),
        math.max(1, (source.width * scale).round()),
      );
      final data = await strip.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Cannot encode text strip');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      strip?.dispose();
      picture.dispose();
    }
  }

  /// Baris hasil baca potongan yang paling mirip dengan [expected].
  static OcrLine? _matchingLine(OcrPage page, String expected) {
    OcrLine? best;
    var bestScore = _minSimilarity;
    for (final block in page.blocks) {
      for (final line in block.lines) {
        final score = _similarity(line.text, expected);
        if (score >= bestScore) {
          best = line;
          bestScore = score;
        }
      }
    }
    return best;
  }

  /// Bagian pasangan huruf [read] yang ada di [expected], tanpa spasi dan
  /// tanda baca. Potongan hanya memuat sebagian baris, jadi yang dinilai hanya
  /// teks yang terbaca.
  static double _similarity(String read, String expected) {
    List<String> pairs(String text) {
      final plain = text.toLowerCase().replaceAll(
        RegExp(r'[^\p{L}\p{N}]', unicode: true),
        '',
      );
      return [
        for (var i = 0; i + 1 < plain.length; i++) plain.substring(i, i + 2),
      ];
    }

    final found = pairs(read);
    final remaining = pairs(expected);
    if (found.isEmpty || found.length < math.min(_minPairs, remaining.length)) {
      return 0;
    }
    return found.where(remaining.remove).length / found.length;
  }

  static bool _readsRightToLeft(OcrLine line) {
    final characters = line.characters;
    if (characters.length < 2) return false;
    return characters.first.boundingBox.center.dx >
        characters.last.boundingBox.center.dx;
  }
}
