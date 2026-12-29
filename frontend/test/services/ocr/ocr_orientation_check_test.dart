import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';
import 'package:eye_lens/services/ocr/ocr_rotation_selector.dart';
import 'package:eye_lens/services/ocr/ocr_service.dart';
import 'package:eye_lens/services/ocr/text_orientation_analyzer.dart';

OcrLineData _line(
  String text,
  double confidence, {
  Rect box = const Rect.fromLTWH(20, 20, 200, 30),
}) =>
    OcrLineData(text: text, boundingBox: box, confidence: confidence, angle: 0);

OcrResult _result(List<OcrLineData> lines) => OcrResult(
  fullText: lines.map((l) => l.text).join('\n'),
  elements: const [],
  imageSize: const Size(400, 300),
  rawLines: lines,
  rawLinesCount: lines.length,
);

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 400, 300),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(400, 300);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Mengembalikan satu halaman per pemanggilan, berurutan.
class _ScriptedEngine implements OcrEngine {
  final List<List<(String, double, Rect)>> passes;

  /// Teks yang hurufnya dilaporkan dari kanan ke kiri, seperti baris terbalik.
  final Set<String> reversed;
  int calls = 0;

  _ScriptedEngine(this.passes, {this.reversed = const {}});

  static List<OcrCharacter> _rightToLeft(
    String text,
    Rect box,
    double confidence,
  ) {
    final width = box.width / text.length;
    return [
      for (var i = 0; i < text.length; i++)
        OcrCharacter(
          text: text[i],
          boundingBox: Rect.fromLTWH(
            box.right - (i + 1) * width,
            box.top,
            width,
            box.height,
          ),
          confidence: confidence,
        ),
    ];
  }

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    final lines = passes[calls++];
    return OcrPage(
      blocks: [
        for (final (text, confidence, box) in lines)
          OcrBlock(
            text: text,
            boundingBox: box,
            lines: [
              OcrLine(
                text: text,
                boundingBox: box,
                angle: 0,
                confidence: confidence,
                characters: reversed.contains(text)
                    ? _rightToLeft(text, box, confidence)
                    : const [],
              ),
            ],
          ),
      ],
    );
  }

  @override
  Future<void> dispose() async {}
}

const _top = Rect.fromLTWH(40, 40, 180, 50);
const _bottom = Rect.fromLTWH(40, 160, 180, 50);
const _left = Rect.fromLTWH(40, 40, 50, 180);
const _right = Rect.fromLTWH(160, 40, 50, 180);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<(OcrResult, _ScriptedEngine)> run(
    List<List<(String, double, Rect)>> passes, {
    Set<String> reversed = const {},
  }) async {
    final engine = _ScriptedEngine(passes, reversed: reversed);
    final service = OcrService(engine: engine);
    addTearDown(service.dispose);
    final result = await service.processImageWithCoordinates(await _png());
    return (result, engine);
  }

  group('cek ulang arah gambar', () {
    test('satu kata terbalik 180 dibetulkan', () async {
      final (result, engine) = await run([
        [('KERTAS', 1.0, _top), ('nSIL', 0.74, _bottom)],
        [('TISU', 1.0, _top), ('KERTAS', 1.0, _bottom)],
      ]);

      expect(result.appliedOrientationRotation, 180);
      expect(result.fullText, contains('TISU'));
      expect(result.fullText, isNot(contains('nSIL')));
      expect(engine.calls, 2);
    });

    test('teks berdiri yang salah arah dicoba 270', () async {
      final (result, engine) = await run([
        [('KERTAS', 1.0, _left), ('NSIL', 0.74, _right)],
        [('TISU', 1.0, _top), ('KERTAS', 1.0, _bottom)],
      ]);

      expect(result.appliedOrientationRotation, 270);
      expect(result.fullText, contains('TISU'));
      expect(engine.calls, 2);
    });

    test('teks yang terbaca yakin tidak diproses ulang', () async {
      final (result, engine) = await run([
        [('TISU', 0.99, _top), ('KERTAS', 0.98, _bottom)],
      ]);

      expect(result.appliedOrientationRotation, 0);
      expect(engine.calls, 1);
    });

    test('foto tegak yang agak buram tidak ikut terbalik', () async {
      final (result, engine) = await run([
        [('Simpan obat ini', 0.86, _top), ('di tempat kering', 0.82, _bottom)],
        [('yeue ueneybuef', 0.81, _top), ('buiay teduat', 0.70, _bottom)],
      ]);

      expect(result.appliedOrientationRotation, 0);
      expect(result.fullText, contains('Simpan obat ini'));
      expect(engine.calls, 2);
    });
  });

  group('baris yakin tetapi urutannya terbalik', () {
    const rows = [
      Rect.fromLTWH(40, 40, 300, 30),
      Rect.fromLTWH(40, 100, 300, 30),
      Rect.fromLTWH(40, 160, 200, 30),
    ];

    test('memicu pembalikan walau confidence tinggi', () async {
      final (result, engine) = await run(
        [
          [
            ('anak anak jauhkan', 0.97, rows[0]),
            ('tempat yang kering', 0.96, rows[1]),
            ('di rak itu ya ada', 0.95, rows[2]),
          ],
          [
            ('di rak itu ya ada.', 0.95, rows[0]),
            ('tempat yang kering', 0.96, rows[1]),
            ('anak anak jauhkan', 0.96, rows[2]),
          ],
        ],
        reversed: {'di rak itu ya ada'},
      );

      expect(result.appliedOrientationRotation, 180);
      expect(engine.calls, 2);
    });

    test('dihitung terhadap arah baca dan mengabaikan baris ragu', () {
      OcrResult read(double angle, double confidence, int rotation) {
        final line = OcrLineData(
          text: 'kemasan',
          boundingBox: const Rect.fromLTWH(20, 20, 200, 30),
          confidence: confidence,
          angle: angle,
        );
        return OcrResult(
          fullText: 'kemasan',
          elements: const [],
          imageSize: const Size(400, 300),
          rawLines: [
            OcrLineData(
              text: line.text,
              boundingBox: line.boundingBox,
              confidence: confidence,
              angle: angle,
              orientation: TextOrientationAnalyzer.analyzeLine(line),
            ),
          ],
          appliedOrientationRotation: rotation,
        );
      }

      expect(OcrRotationSelector.isReadUpsideDown(read(180, 0.97, 0)), isTrue);
      expect(OcrRotationSelector.isReadUpsideDown(read(180, 0.55, 0)), isFalse);
      expect(OcrRotationSelector.isReadUpsideDown(read(0, 0.97, 0)), isFalse);
      // Hasil rotasi 180 dipetakan balik: "terbalik" di gambar asli berarti tegak.
      expect(
        OcrRotationSelector.isReadUpsideDown(read(180, 0.97, 180)),
        isFalse,
      );
      expect(OcrRotationSelector.isReadUpsideDown(read(0, 0.97, 180)), isTrue);
    });
  });

  group('aturan pendukung', () {
    test('baris pendek atau porsi kecil yang ragu diabaikan', () {
      expect(
        OcrRotationSelector.hasDoubtfulText([
          _line('A', 0.4),
          _line('0', 0.6),
          _line('APOTEK SEHAT SELALU', 0.99),
        ]),
        isFalse,
      );
      expect(
        OcrRotationSelector.hasDoubtfulText([
          _line('kode', 0.5),
          _line('Simpan obat ini di tempat yang kering dan sejuk', 0.99),
        ]),
        isFalse,
      );
      expect(OcrRotationSelector.hasDoubtfulText(const []), isFalse);
    });

    test('selisih kecil hanya diterima bila kandidat nyaris sempurna', () {
      final current = _result([_line('Diminum tiga kali', 0.80)]);

      expect(
        OcrRotationSelector.isClearlyMoreReliable(
          current,
          _result([_line('Diminum tiga kali', 0.84)]),
        ),
        isFalse,
      );
      expect(
        OcrRotationSelector.isClearlyMoreReliable(
          _result([_line('Diminum tiga kali', 0.95)]),
          _result([_line('Diminum tiga kali', 0.98)]),
        ),
        isTrue,
      );
    });

    test('kandidat yang kehilangan banyak teks ditolak', () {
      expect(
        OcrRotationSelector.isClearlyMoreReliable(
          _result([_line('Diminum tiga kali sehari', 0.75)]),
          _result([_line('Diminum', 0.99)]),
        ),
        isFalse,
      );
    });

    test('arah yang dicoba mengikuti bentuk kotak teks', () {
      final mendatar = [_line('KERTAS', 0.8)];
      final berdiri = [
        _line('KERTAS', 0.8, box: const Rect.fromLTWH(10, 10, 50, 180)),
      ];

      expect(OcrRotationSelector.verificationRotations(mendatar, 0), [180]);
      expect(OcrRotationSelector.verificationRotations(mendatar, 180), isEmpty);
      expect(OcrRotationSelector.verificationRotations(berdiri, 0), [270, 90]);
      expect(OcrRotationSelector.verificationRotations(berdiri, 90), [270]);
    });
  });
}
