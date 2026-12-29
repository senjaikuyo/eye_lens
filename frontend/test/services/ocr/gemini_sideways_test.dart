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

/// Pass 1 melihat teks berdiri, pass sesudah diputar melihatnya mendatar.
class _SidewaysEngine implements OcrEngine {
  int calls = 0;

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    final first = calls++ == 0;
    return OcrPage(
      blocks: [
        for (var i = 0; i < 4; i++)
          _block(
            'baris nomor $i',
            first
                ? Rect.fromLTWH(100.0 + i * 60, 200, 30, 300)
                : Rect.fromLTWH(100, 100.0 + i * 60, 300, 30),
            first ? 90 : 0,
          ),
      ],
    );
  }

  static OcrBlock _block(String text, Rect box, double angle) => OcrBlock(
    text: text,
    boundingBox: box,
    lines: [
      OcrLine(text: text, boundingBox: box, angle: angle, confidence: 0.99),
    ],
  );

  @override
  Future<void> dispose() async {}
}

class _BlankEngine implements OcrEngine {
  int calls = 0;

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    calls++;
    return OcrPage.empty;
  }

  @override
  Future<void> dispose() async {}
}

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, _width.toDouble(), _height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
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
    final result = await serviceWith(
      _SidewaysEngine(),
    ).processImageWithGemini(await _png(), _gemini(_sideways));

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
    final result = await serviceWith(
      _SidewaysEngine(),
    ).processImageWithGemini(await _png(), _gemini(_sideways));

    final title = result.rawLines.firstWhere((l) => l.text == 'Identifikasi');
    expect(result.imageSize, const Size(590, 1056));
    expect(title.boundingBox.left, closeTo(335, 1));
    expect(title.boundingBox.top, closeTo(361, 1));
    expect(title.boundingBox.right, closeTo(347, 1));
    expect(title.boundingBox.bottom, closeTo(422, 1));
  });

  test('foto tegak tidak menjalankan mesin offline', () async {
    final engine = _BlankEngine();
    final result = await serviceWith(engine).processImageWithGemini(
      await _png(),
      _gemini(const [
        ('Judul dokumen', 40, 40, 300, 70),
        ('Isi baris pertama', 40, 90, 400, 120),
      ]),
    );

    expect(engine.calls, 0);
    expect(result.appliedOrientationRotation, 0);
  });

  test('arah tidak diketahui: teks tetap lengkap tanpa diputar', () async {
    final result = await serviceWith(
      _BlankEngine(),
    ).processImageWithGemini(await _png(), _gemini(_sideways));

    expect(result.appliedOrientationRotation, 0);
    expect(result.rawLines, hasLength(_sideways.length));
  });
}
