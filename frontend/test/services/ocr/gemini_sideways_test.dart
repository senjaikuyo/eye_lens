import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/services/ocr/gemini_ocr_api_service.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/ocr_service.dart';

const _width = 590;
const _height = 1056;

/// Tabel yang difoto miring: (teks, kiri, atas, kanan, bawah) dalam piksel.
/// Posisi diperkirakan dari tangkapan layar perangkat.
const _sideways = <(String, double, double, double, double)>[
  ('Hasil yang Diharapkan', 467, 333, 480, 446),
  ('Hasil Pengamatan', 469, 501, 482, 590),
  ('Kesimpulan', 471, 673, 484, 732),
  ('Gambar terambil dan', 443, 338, 454, 441),
  ('diproses, teks tampil, serta', 428, 326, 440, 453),
  ('aplikasi mengeluarkan suara', 413, 320, 425, 460),
  ('Gambar terambil dan', 445, 495, 456, 598),
  ('diproses, teks tampil, serta', 430, 482, 442, 610),
  ('aplikasi mengeluarkan suara', 414, 478, 427, 614),
  ('Hasil pengamatan sesuai', 425, 643, 437, 763),
  ('Identifikasi', 335, 361, 347, 422),
  ('KU-030', 337, 606, 349, 646),
  ('Nama Kasus Uji', 308, 351, 319, 432),
  ('Mengambil gambar teks', 310, 507, 322, 744),
  ('Skenario', 177, 528, 189, 571),
  ('1. Arahkan kamera ke teks cetak.', 153, 341, 165, 505),
  ('2. Tekan tombol kamera bulat.', 136, 341, 148, 490),
];

GeminiOcrResult _gemini(List<(String, double, double, double, double)> rows) {
  int x(double v) => (v / _width * 1000).round();
  int y(double v) => (v / _height * 1000).round();
  return GeminiOcrResult(
    text: rows.map((row) => row.$1).join('\n'),
    lines: [
      for (final (text, left, top, right, bottom) in rows)
        GeminiOcrLine(text: text, box: [y(top), x(left), y(bottom), x(right)]),
    ],
  );
}

const _target = '1. Arahkan kamera ke teks cetak.';

/// Cara mesin offline palsu bereaksi terhadap potongan yang terbalik.
enum _UpsideDown { unreadable, flippedByClassifier }

/// Membaca warna penanda pada potongan: merah = awal baris, biru = akhir.
/// Potongan terbaca tegak bila merah berada di kiri.
class _StripEngine implements OcrEngine {
  _StripEngine({
    this.upsideDown = _UpsideDown.unreadable,
    this.text = _target,
    this.fail = false,
  });

  final _UpsideDown upsideDown;
  final String text;
  final bool fail;
  final stripSizes = <Size>[];

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    if (fail) throw StateError('mesin offline rusak');
    final image = await decodeImageFromList(
      await File(tempFilePath).readAsBytes(),
    );
    final rgba = (await image.toByteData())!;
    stripSizes.add(Size(image.width.toDouble(), image.height.toDouble()));

    var redSum = 0, redCount = 0, blueSum = 0, blueCount = 0;
    for (var i = 0; i < rgba.lengthInBytes; i += 4) {
      final r = rgba.getUint8(i), g = rgba.getUint8(i + 1);
      final b = rgba.getUint8(i + 2);
      final x = (i ~/ 4) % image.width;
      if (r > 200 && g < 60 && b < 60) {
        redSum += x;
        redCount++;
      } else if (b > 200 && r < 60 && g < 60) {
        blueSum += x;
        blueCount++;
      }
    }
    image.dispose();
    if (redCount == 0 || blueCount == 0) return OcrPage.empty;

    final upright = redSum / redCount < blueSum / blueCount;
    if (!upright && upsideDown == _UpsideDown.unreadable) {
      return _page('zqxv wkjp', leftToRight: true);
    }
    return _page(text, leftToRight: upright);
  }

  static OcrPage _page(String text, {required bool leftToRight}) {
    OcrCharacter character(String value, double x) =>
        OcrCharacter(text: value, boundingBox: Rect.fromLTWH(x, 10, 8, 30));
    const box = Rect.fromLTWH(10, 10, 300, 30);
    return OcrPage(
      blocks: [
        OcrBlock(
          text: text,
          boundingBox: box,
          lines: [
            OcrLine(
              text: text,
              boundingBox: box,
              confidence: 0.99,
              characters: [
                character(text[0], leftToRight ? 10 : 302),
                character(text[text.length - 1], leftToRight ? 302 : 10),
              ],
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<void> dispose() async {}
}

/// Foto putih; baris [_target] diberi warna penanda sesuai arah bacanya.
Future<Uint8List> _png({bool topToBottom = true}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final (_, left, top, right, bottom) = _sideways.firstWhere(
    (row) => row.$1 == _target,
  );
  final middle = (top + bottom) / 2;
  const red = ui.Color(0xFFFF0000), blue = ui.Color(0xFF0000FF);
  canvas.drawRect(
    Rect.fromLTRB(left, top, right, middle),
    ui.Paint()..color = topToBottom ? red : blue,
  );
  canvas.drawRect(
    Rect.fromLTRB(left, middle, right, bottom),
    ui.Paint()..color = topToBottom ? blue : red,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(_width, _height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  OcrService serviceWith(OcrEngine engine) {
    final service = OcrService(engine: engine);
    addTearDown(service.dispose);
    return service;
  }

  test('foto miring dibaca tegak dan per kolom', () async {
    final result = await serviceWith(_StripEngine())
        .processImageWithGemini(await _png(), _gemini(_sideways));

    expect(result.appliedOrientationRotation, 270);

    final text = result.fullText;
    var previous = -1;
    for (final part in [
      'Hasil yang Diharapkan',
      'Identifikasi',
      'Nama Kasus Uji',
      'Skenario',
      '1. Arahkan',
      '2. Tekan',
    ]) {
      final at = text.indexOf(part);
      expect(at, greaterThan(previous), reason: '"$part" salah urutan:\n$text');
      previous = at;
    }
    // Isi satu sel tidak boleh diselingi sel kolom sebelahnya.
    expect(
      text,
      contains(
        'Gambar terambil dan\ndiproses, teks tampil, serta\n'
        'aplikasi mengeluarkan suara',
      ),
      reason: text,
    );
  });

  test('kotak hasil tetap menempel pada gambar asli', () async {
    final result = await serviceWith(_StripEngine())
        .processImageWithGemini(await _png(), _gemini(_sideways));

    final title = result.rawLines.firstWhere((l) => l.text == 'Identifikasi');
    expect(result.imageSize, const Size(590, 1056));
    expect(title.boundingBox.left, closeTo(335, 1));
    expect(title.boundingBox.top, closeTo(361, 1));
    expect(title.boundingBox.right, closeTo(347, 1));
    expect(title.boundingBox.bottom, closeTo(422, 1));
  });

  for (final upsideDown in _UpsideDown.values) {
    for (final (topToBottom, expected) in [(true, 270), (false, 90)]) {
      test('arah $expected, potongan terbalik ${upsideDown.name}', () async {
        final engine = _StripEngine(upsideDown: upsideDown);
        final result = await serviceWith(engine).processImageWithGemini(
          await _png(topToBottom: topToBottom),
          _gemini(_sideways),
        );

        expect(result.appliedOrientationRotation, expected);
      });
    }
  }

  test('yang dibaca mesin offline hanya potongan kecil satu baris', () async {
    final engine = _StripEngine();
    await serviceWith(engine)
        .processImageWithGemini(await _png(), _gemini(_sideways));

    expect(engine.stripSizes.length, lessThanOrEqualTo(2));
    for (final size in engine.stripSizes) {
      expect(size.width * size.height, lessThan(_width * _height * 0.1));
      expect(size.width, greaterThan(size.height * 2));
      // Baris panjang dipotong: membaca baris utuh makan waktu berdetik-detik.
      expect(size.width, lessThan(size.height * 6));
    }
  });

  test('potongan hanya memuat sebagian baris: arah tetap ketemu', () async {
    final result = await serviceWith(_StripEngine(text: 'kamera ke'))
        .processImageWithGemini(await _png(), _gemini(_sideways));

    expect(result.appliedOrientationRotation, 270);
  });

  test('foto tegak tidak menjalankan mesin offline', () async {
    final engine = _StripEngine();
    final result = await serviceWith(engine).processImageWithGemini(
      await _png(),
      _gemini(const [
        ('Judul dokumen', 40, 40, 300, 70),
        ('Isi baris pertama', 40, 90, 400, 120),
      ]),
    );

    expect(engine.stripSizes, isEmpty);
    expect(result.appliedOrientationRotation, 0);
  });

  for (final (name, engine) in [
    ('bacaan tidak cocok', _StripEngine(text: 'lain sama sekali')),
    ('mesin offline gagal', _StripEngine(fail: true)),
  ]) {
    test('$name: teks tetap lengkap tanpa diputar', () async {
      final result = await serviceWith(engine)
          .processImageWithGemini(await _png(), _gemini(_sideways));

      expect(result.appliedOrientationRotation, 0);
      expect(result.rawLines, hasLength(_sideways.length));
    });
  }
}
