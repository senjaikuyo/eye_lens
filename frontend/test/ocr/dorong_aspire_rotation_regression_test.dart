import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/orientation/image_orientation_analyzer.dart';
import 'package:eye_lens/features/ocr/orientation/orientation_aware_reading_order.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation.dart';
import 'package:eye_lens/features/ocr/orientation/text_orientation_analyzer.dart';
import 'package:eye_lens/features/ocr/reading_order/stacked_vertical_ocr_helper.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';
import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

Future<Uint8List> _createStackedSignPng({
  int width = 320,
  int height = 460,
  int glyphCount = 6,
  bool drawBorders = true,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  // Latar abu-abu terang di luar papan
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFD8D0C0),
  );
  // Papan putih di tengah
  const signLeft = 90.0;
  const signRight = 230.0;
  canvas.drawRect(
    Rect.fromLTRB(signLeft, 0, signRight, height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  if (drawBorders) {
    final borderPaint = ui.Paint()
      ..color = const ui.Color(0xFF101010)
      ..strokeWidth = 5.0;
    // Garis bingkai vertikal sedikit miring (meniru foto asli DORONG)
    canvas.drawLine(
      const Offset(signLeft + 10, 0),
      Offset(signLeft + 16, height.toDouble()),
      borderPaint,
    );
    canvas.drawLine(
      const Offset(signRight - 14, 0),
      Offset(signRight - 8, height.toDouble()),
      borderPaint,
    );
  }

  // 6 blok huruf gelap bertumpuk vertikal
  final glyphPaint = ui.Paint()..color = const ui.Color(0xFF111111);
  for (var i = 0; i < glyphCount; i++) {
    final top = 22.0 + i * 70.0;
    canvas.drawRect(Rect.fromLTWH(130, top, 60, 48), glyphPaint);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Future<Uint8List> _createBlankPng({int width = 240, int height = 320}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFEAEAEA),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

class _FakeStackedOcrEngine implements OcrEngine, TextRegionOcrEngine {
  final List<Rect> regions;
  final OcrPage pass1Page;
  final String horizontalStripText;
  int recognizeCalls = 0;
  int detectRegionCalls = 0;

  _FakeStackedOcrEngine({
    required this.regions,
    required this.pass1Page,
    required this.horizontalStripText,
  });

  @override
  Future<List<Rect>> detectRegions(String tempFilePath) async {
    detectRegionCalls++;
    return regions;
  }

  @override
  Future<OcrPage> recognize(String tempFilePath) async {
    recognizeCalls++;
    if (tempFilePath.contains('ocr_ephemeral_strip_')) {
      final chars = horizontalStripText.split('');
      const startX = 48.0;
      const charW = 64.0;
      const gap = 12.0;
      final charBoxes = <OcrCharacter>[];
      for (var i = 0; i < chars.length; i++) {
        final left = startX + i * (charW + gap);
        charBoxes.add(
          OcrCharacter(
            text: chars[i],
            boundingBox: Rect.fromLTWH(left, 32, charW, 64),
            confidence: 0.96,
          ),
        );
      }
      final bounds = charBoxes
          .map((c) => c.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      return OcrPage(
        blocks: [
          OcrBlock(
            text: horizontalStripText,
            boundingBox: bounds,
            lines: [
              OcrLine(
                text: horizontalStripText,
                boundingBox: bounds,
                angle: 0,
                confidence: 0.96,
                characters: charBoxes,
              ),
            ],
          ),
        ],
      );
    }
    return pass1Page;
  }

  @override
  Future<void> dispose() async {}
}

OcrBlockData _singleLineBlock(
  String text,
  Rect box, {
  double? confidence = 0.92,
  double angle = 0,
  List<OcrWordData> elements = const [],
}) {
  final line = OcrLineData(
    text: text,
    boundingBox: box,
    confidence: confidence,
    angle: angle,
    elements: elements,
    orientation: TextOrientationAnalyzer.analyzeLine(
      OcrLineData(
        text: text,
        boundingBox: box,
        confidence: confidence,
        angle: angle,
        elements: elements,
      ),
    ),
  );
  return OcrBlockData(text: text, boundingBox: box, lines: [line]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Kasus 1: DORONG vertikal bertumpuk', () {
    test(
      'memulihkan papan DORONG berbingkai miring menjadi D/O/R/O/N/G satu per satu tanpa rotasi 90/270',
      () async {
        final png = await _createStackedSignPng();
        final engine = _FakeStackedOcrEngine(
          regions: const [Rect.fromLTRB(90, 0, 230, 460)],
          pass1Page: OcrPage.empty,
          horizontalStripText: 'DORONG',
        );
        final service = OcrService(engine: engine);
        addTearDown(service.dispose);

        final result = await service.processImageWithCoordinates(png);

        expect(result.fullText, 'D\nO\nR\nO\nN\nG');
        expect(
          result.formattedResult!.allWords.map((w) => w.text).toList(),
          ['D', 'O', 'R', 'O', 'N', 'G'],
        );
        expect(result.appliedOrientationRotation, 0);
        // Hanya 1 pass awal + 1 pass strip horizontal (tidak ada pass rotasi 90/270)
        expect(engine.recognizeCalls, 2);
      },
    );

    test(
      'whole-image fallback tetap memulihkan DORONG walau detektor tidak mengembalikan region',
      () async {
        final png = await _createStackedSignPng();
        final engine = _FakeStackedOcrEngine(
          regions: const [],
          pass1Page: OcrPage.empty,
          horizontalStripText: 'DORONG',
        );
        final service = OcrService(engine: engine);
        addTearDown(service.dispose);

        final result = await service.processImageWithCoordinates(png);

        expect(result.fullText, 'D\nO\nR\nO\nN\nG');
        expect(result.appliedOrientationRotation, 0);
      },
    );

    test(
      'gambar polos tanpa teks tetap kosong (tidak memicu hasil palsu)',
      () async {
        final blank = await _createBlankPng();
        final engine = _FakeStackedOcrEngine(
          regions: const [],
          pass1Page: OcrPage.empty,
          horizontalStripText: 'SHOULD_NOT_RUN',
        );
        final service = OcrService(engine: engine);
        addTearDown(service.dispose);

        final result = await service.processImageWithCoordinates(blank);

        expect(result.fullText.trim(), isEmpty);
        expect(engine.recognizeCalls, 1);
      },
    );

    test(
      'punggung buku miring 90° yang sudah terbaca baik di pass 1 tidak diganggu fallback',
      () {
        const spineRegion = Rect.fromLTWH(100, 20, 40, 260);
        final pass1Lines = [
          const OcrLineData(
            text: 'LASKAR PELANGI',
            boundingBox: spineRegion,
            confidence: 0.91,
            angle: 90,
          ),
        ];

        final candidates = StackedVerticalOcrHelper.selectCandidateStrips(
          detectedRegions: const [spineRegion],
          pass1Lines: pass1Lines,
          imageSize: const Size(300, 400),
        );

        expect(candidates, isEmpty);
      },
    );
  });

  group('Kasus 2: Aspire 7 berkelompok (Recursive XY-Cut)', () {
    test(
      'Aspire 7 dibaca judul dulu, lalu baris ikon kiri-ke-kanan, lalu baris caption kiri-ke-kanan (2-baris menyatu per kolom)',
      () {
        // Urutan blok sengaja diacak dan koordinat Y punya variasi realistis
        // seperti foto stiker Aspire 7 asli (1 blok = 1 baris seperti output PP-OCRv5).
        final blocks = [
          _singleLineBlock('Dual Memory', const Rect.fromLTWH(790, 520, 105, 16)),
          _singleLineBlock('PCIe', const Rect.fromLTWH(775, 340, 55, 22)),
          _singleLineBlock('Multi Color Backlit', const Rect.fromLTWH(445, 500, 130, 16)),
          _singleLineBlock('HDMI', const Rect.fromLTWH(605, 382, 140, 28)),
          _singleLineBlock('Refresh rate:144Hz', const Rect.fromLTWH(95, 510, 145, 18)),
          _singleLineBlock('A', const Rect.fromLTWH(485, 368, 36, 36)),
          _singleLineBlock('Dual SSD', const Rect.fromLTWH(800, 500, 75, 16)),
          _singleLineBlock('Aspire 7', const Rect.fromLTWH(420, 210, 180, 48)),
          _singleLineBlock('With 15 Color Option', const Rect.fromLTWH(430, 520, 155, 16)),
          _singleLineBlock('144Hz', const Rect.fromLTWH(100, 380, 140, 34)),
          _singleLineBlock('Copilot Key', const Rect.fromLTWH(290, 510, 95, 18)),
          _singleLineBlock('SSD', const Rect.fromLTWH(800, 370, 50, 22)),
          _singleLineBlock('HDMI1.4', const Rect.fromLTWH(640, 510, 75, 18)),
        ];

        final resolved = OrientationAwareReadingOrder.resolve(blocks);
        final orderedTexts = resolved
            .expand((b) => b.lines)
            .map((l) => l.text)
            .toList();

        expect(orderedTexts, [
          'Aspire 7',
          '144Hz',
          'A',
          'HDMI',
          'PCIe',
          'SSD',
          'Refresh rate:144Hz',
          'Copilot Key',
          'Multi Color Backlit',
          'With 15 Color Option',
          'HDMI1.4',
          'Dual SSD',
          'Dual Memory',
        ]);

        // Pastikan tidak ada satu pun teks kecil (mis. A, PCIe, SSD, HDMI1.4) yang hilang.
        final formatted = TextFormatter.format(
          OcrDocumentData(blocks: blocks, rawText: ''),
        );
        for (final expected in orderedTexts) {
          expect(formatted.fullText, contains(expected));
        }
      },
    );

    test(
      'judul lebar penuh di atas artikel 2 kolom dibaca judul dulu lalu kolom kiri tuntas baru kolom kanan',
      () {
        final blocks = [
          _singleLineBlock('Kolom Kanan 1', const Rect.fromLTWH(320, 120, 200, 24)),
          _singleLineBlock('Kolom Kanan 2', const Rect.fromLTWH(320, 152, 200, 24)),
          _singleLineBlock('JUDUL ARTIKEL UTAMA', const Rect.fromLTWH(40, 30, 480, 36)),
          _singleLineBlock('Kolom Kiri 2', const Rect.fromLTWH(40, 152, 200, 24)),
          _singleLineBlock('Kolom Kiri 1', const Rect.fromLTWH(40, 120, 200, 24)),
        ];

        final resolved = OrientationAwareReadingOrder.resolve(blocks);
        expect(
          resolved.expand((b) => b.lines).map((l) => l.text).toList(),
          [
            'JUDUL ARTIKEL UTAMA',
            'Kolom Kiri 1',
            'Kolom Kiri 2',
            'Kolom Kanan 1',
            'Kolom Kanan 2',
          ],
        );
      },
    );

    test(
      'caption 2-baris rata tengah dengan kotak DBNet tumpang tindih tipis tetap dibaca atas dulu baru bawah',
      () {
        // Simulasi unclip DBNet: tepi bawah "Multi Color Backlit" (522) dan
        // "Dual SSD" (522) tumpang tindih 6px dengan tepi atas baris bawahnya
        // (516), sementara baris bawah lebih lebar sehingga left-nya lebih kecil.
        final blocks = [
          _singleLineBlock('Refresh rate:144Hz', const Rect.fromLTWH(95, 506, 145, 22)),
          _singleLineBlock('Copilot Key', const Rect.fromLTWH(290, 506, 95, 22)),
          _singleLineBlock('With 15ColorOption', const Rect.fromLTWH(425, 516, 165, 22)),
          _singleLineBlock('Multi Color Backlit', const Rect.fromLTWH(445, 498, 130, 24)),
          _singleLineBlock('HDMI1.4', const Rect.fromLTWH(640, 506, 75, 22)),
          _singleLineBlock('Dual Memory', const Rect.fromLTWH(785, 516, 115, 22)),
          _singleLineBlock('Dual SSD', const Rect.fromLTWH(800, 498, 80, 24)),
        ];

        final resolved = OrientationAwareReadingOrder.resolve(blocks);
        expect(
          resolved.expand((b) => b.lines).map((l) => l.text).toList(),
          [
            'Refresh rate:144Hz',
            'Copilot Key',
            'Multi Color Backlit',
            'With 15ColorOption',
            'HDMI1.4',
            'Dual SSD',
            'Dual Memory',
          ],
        );
      },
    );
  });

  group('Kasus 3: Anti bug rotasi landscape (tidak pernah salah baca dari bawah)', () {
    test(
      'stiker landscape banyak kata tunggal + 2 baris teks kecil salah flip cls.onnx tetap tegak dan tidak dirotasi 180°',
      () {
        final lines = [
          const OcrLineData(
            text: 'Aspire 7',
            boundingBox: Rect.fromLTWH(420, 210, 180, 48),
            angle: 0,
            confidence: 0.96,
            elements: [
              OcrWordData(text: 'Aspire', boundingBox: Rect.fromLTWH(420, 210, 120, 48)),
              OcrWordData(text: '7', boundingBox: Rect.fromLTWH(555, 210, 40, 48)),
            ],
          ),
          const OcrLineData(
            text: '144Hz',
            boundingBox: Rect.fromLTWH(100, 380, 140, 34),
            angle: 0,
            confidence: 0.94,
          ),
          const OcrLineData(
            text: 'A',
            boundingBox: Rect.fromLTWH(485, 368, 36, 36),
            angle: 0,
            confidence: 0.89,
          ),
          const OcrLineData(
            text: 'HDMI',
            boundingBox: Rect.fromLTWH(605, 382, 140, 28),
            angle: 0,
            confidence: 0.95,
          ),
          const OcrLineData(
            text: 'PCIe',
            boundingBox: Rect.fromLTWH(775, 340, 55, 22),
            angle: 0,
            confidence: 0.88,
          ),
          const OcrLineData(
            text: 'SSD',
            boundingBox: Rect.fromLTWH(800, 370, 50, 22),
            angle: 0,
            confidence: 0.88,
          ),
          // Simulasi 2 baris caption kecil ber-confidence rendah (< 0.65) yang
          // koordinat X karakternya keliru dibalik oleh cls.onnx (dx < 0)
          const OcrLineData(
            text: 'Copilot Key',
            boundingBox: Rect.fromLTWH(290, 510, 95, 18),
            angle: 0,
            confidence: 0.56,
            elements: [
              OcrWordData(text: 'Copilot', boundingBox: Rect.fromLTWH(340, 510, 45, 18)),
              OcrWordData(text: 'Key', boundingBox: Rect.fromLTWH(290, 510, 35, 18)),
            ],
          ),
          const OcrLineData(
            text: 'Dual Memory',
            boundingBox: Rect.fromLTWH(790, 520, 105, 16),
            angle: 0,
            confidence: 0.54,
            elements: [
              OcrWordData(text: 'Dual', boundingBox: Rect.fromLTWH(850, 520, 40, 16)),
              OcrWordData(text: 'Memory', boundingBox: Rect.fromLTWH(790, 520, 55, 16)),
            ],
          ),
        ];

        final analysis = TextOrientationAnalyzer.analyze(lines);
        expect(analysis.dominantOrientation, TextOrientation.up);
        expect(analysis.uprightShare, greaterThanOrEqualTo(0.8));

        final plan = ImageOrientationAnalyzer.plan(analysis);
        expect(plan.needsRecognition, isFalse);
        expect(plan.candidateRotations, isEmpty);
      },
    );

    test(
      'kandidat rotasi 180° tidak bisa menang palsu atas pass 1 tegak yang sehat',
      () {
        const pass1Lines = [
          OcrLineData(
            text: 'Aspire 7',
            boundingBox: Rect.fromLTWH(420, 210, 180, 48),
            angle: 0,
            confidence: 0.94,
          ),
          OcrLineData(
            text: 'Refresh rate:144Hz',
            boundingBox: Rect.fromLTWH(95, 510, 145, 18),
            angle: 0,
            confidence: 0.88,
          ),
        ];
        const upsideDownCandidateLines = [
          OcrLineData(
            text: 'Aspire 7',
            boundingBox: Rect.fromLTWH(420, 510, 180, 48),
            angle: 0,
            confidence: 0.82,
          ),
          OcrLineData(
            text: 'Refresh rate:144Hz',
            boundingBox: Rect.fromLTWH(780, 210, 145, 18),
            angle: 0,
            confidence: 0.78,
          ),
        ];

        final pass1 = OcrResult(
          fullText: 'Aspire 7\nRefresh rate:144Hz',
          elements: const [],
          imageSize: const Size(1024, 768),
          rawLines: pass1Lines,
          rawLinesCount: pass1Lines.length,
        );
        final candidate = OcrResult(
          fullText: 'Aspire 7\nRefresh rate:144Hz',
          elements: const [],
          imageSize: const Size(1024, 768),
          rawLines: upsideDownCandidateLines,
          rawLinesCount: upsideDownCandidateLines.length,
        );

        final better = OcrService.isRotatedCandidateBetter(
          pass1: pass1,
          pass1Analysis: TextOrientationAnalyzer.analyze(pass1Lines),
          candidate: candidate,
          candidateAnalysis: TextOrientationAnalyzer.analyze(
            upsideDownCandidateLines,
          ),
          degrees: 180,
        );

        expect(better, isFalse);
      },
    );

    test(
      'foto yang benar-benar terbalik 180° tetap diperbaiki oleh kandidat rotasi 180°',
      () {
        const pass1UpsideDownLines = [
          OcrLineData(
            text: 'TISU LEMBUT',
            boundingBox: Rect.fromLTWH(40, 200, 260, 30),
            angle: 180,
            confidence: 0.62,
          ),
          OcrLineData(
            text: '600 Sheets',
            boundingBox: Rect.fromLTWH(40, 100, 160, 20),
            angle: 180,
            confidence: 0.58,
          ),
        ];
        const candidateUprightLines = [
          OcrLineData(
            text: 'TISU LEMBUT',
            boundingBox: Rect.fromLTWH(40, 40, 260, 30),
            angle: 0,
            confidence: 0.96,
          ),
          OcrLineData(
            text: '600 Sheets',
            boundingBox: Rect.fromLTWH(40, 140, 160, 20),
            angle: 0,
            confidence: 0.94,
          ),
        ];

        final pass1 = OcrResult(
          fullText: 'TISU LEMBUT\n600 Sheets',
          elements: const [],
          imageSize: const Size(400, 300),
          rawLines: pass1UpsideDownLines,
          rawLinesCount: 2,
        );
        final candidate = OcrResult(
          fullText: 'TISU LEMBUT\n600 Sheets',
          elements: const [],
          imageSize: const Size(400, 300),
          rawLines: candidateUprightLines,
          rawLinesCount: 2,
        );

        final better = OcrService.isRotatedCandidateBetter(
          pass1: pass1,
          pass1Analysis: TextOrientationAnalyzer.analyze(pass1UpsideDownLines),
          candidate: candidate,
          candidateAnalysis: TextOrientationAnalyzer.analyze(
            candidateUprightLines,
          ),
          degrees: 180,
        );

        expect(better, isTrue);
      },
    );
  });
}
