import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';
import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

void main() {
  group('TextFormatter Tests', () {
    test('1. Tanda hubung dan batas baris dipertahankan', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: 'revolu-\nsi industri 4.0',
            boundingBox: const Rect.fromLTWH(50, 100, 300, 60),
            lines: [
              OcrLineData(
                text: 'revolu-',
                boundingBox: const Rect.fromLTWH(50, 100, 300, 25),
              ),
              OcrLineData(
                text: 'si industri 4.0',
                boundingBox: const Rect.fromLTWH(50, 130, 300, 25),
              ),
            ],
          ),
        ],
        rawText: 'revolu-\nsi industri 4.0',
      );

      final result = TextFormatter.format(doc);
      expect(result.paragraphs.length, 1);
      expect(result.fullText, 'revolu-\nsi industri 4.0');
      expect(result.paragraphs.first.text, 'revolu-\nsi industri 4.0');
    });

    test('2. Baris dalam satu paragraf tetap dipisahkan newline', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: 'Ini adalah kalimat pertama dari buku ini\nyang mengalir bersambung ke baris kedua.',
            boundingBox: const Rect.fromLTWH(40, 100, 400, 65),
            lines: [
              OcrLineData(
                text: 'Ini adalah kalimat pertama dari buku ini',
                boundingBox: const Rect.fromLTWH(40, 100, 380, 26),
              ),
              OcrLineData(
                text: 'yang mengalir bersambung ke baris kedua.',
                boundingBox: const Rect.fromLTWH(40, 132, 350, 26),
              ),
            ],
          ),
        ],
        rawText: 'Ini adalah kalimat pertama dari buku ini\nyang mengalir bersambung ke baris kedua.',
      );

      final result = TextFormatter.format(doc);
      expect(result.paragraphs.length, 1);
      expect(
        result.fullText,
        'Ini adalah kalimat pertama dari buku ini\nyang mengalir bersambung ke baris kedua.',
      );
    });

    test(
      '3. Memisahkan paragraf baru jika jarak vertikal > 0.8x tinggi baris',
      () {
        // Tinggi baris 20. Jarak baris 1 ke baris 2 = 180 - 120 = 60 (> 0.8 * 20 = 16)
        final doc = OcrDocumentData(
          blocks: [
            OcrBlockData(
              text: 'Paragraf pembuka selesai.',
              boundingBox: const Rect.fromLTWH(50, 100, 400, 20),
              lines: [
                OcrLineData(
                  text: 'Paragraf pembuka selesai.',
                  boundingBox: const Rect.fromLTWH(50, 100, 400, 20),
                ),
              ],
            ),
            OcrBlockData(
              text: 'Paragraf kedua dimulai di sini.',
              boundingBox: const Rect.fromLTWH(50, 180, 400, 20),
              lines: [
                OcrLineData(
                  text: 'Paragraf kedua dimulai di sini.',
                  boundingBox: const Rect.fromLTWH(50, 180, 400, 20),
                ),
              ],
            ),
          ],
          rawText: 'Paragraf pembuka selesai.\nParagraf kedua dimulai di sini.',
        );

        final result = TextFormatter.format(doc);
        expect(result.paragraphs.length, 2);
        expect(
          result.fullText,
          'Paragraf pembuka selesai.\n\nParagraf kedua dimulai di sini.',
        );
        expect(result.paragraphs[0].text, 'Paragraf pembuka selesai.');
        expect(result.paragraphs[1].text, 'Paragraf kedua dimulai di sini.');
      },
    );

    test('4. Item daftar (angka, bullet) tetap berdiri sendiri satu baris per item', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: '1. Langkah pertama\n2. Langkah kedua\n• Catatan tambahan',
            boundingBox: const Rect.fromLTWH(50, 100, 300, 90),
            lines: [
              OcrLineData(
                text: '1. Langkah pertama',
                boundingBox: const Rect.fromLTWH(50, 100, 300, 24),
              ),
              OcrLineData(
                text: '2. Langkah kedua',
                boundingBox: const Rect.fromLTWH(50, 130, 300, 24),
              ),
              OcrLineData(
                text: '• Catatan tambahan',
                boundingBox: const Rect.fromLTWH(50, 160, 300, 24),
              ),
            ],
          ),
        ],
        rawText: '1. Langkah pertama\n2. Langkah kedua\n• Catatan tambahan',
      );

      final result = TextFormatter.format(doc);
      expect(result.paragraphs.length, 3);
      expect(result.paragraphs[0].isListItem, true);
      expect(result.paragraphs[1].isListItem, true);
      expect(result.paragraphs[2].isListItem, true);
      expect(
        result.fullText,
        '1. Langkah pertama\n\n2. Langkah kedua\n\n• Catatan tambahan',
      );
    });

    test('5. Multi-kolom diurutkan kolom demi kolom dari kiri ke kanan', () {
      // Kolom 1 di X: 40..240, Kolom 2 di X: 300..500
      final doc = OcrDocumentData(
        blocks: [
          // Blok kolom kanan (atas)
          OcrBlockData(
            text: 'Kolom Kanan Baris 1',
            boundingBox: const Rect.fromLTWH(300, 100, 200, 30),
            lines: [
              OcrLineData(
                text: 'Kolom Kanan Baris 1',
                boundingBox: const Rect.fromLTWH(300, 100, 200, 30),
              ),
            ],
          ),
          // Blok kolom kiri (atas)
          OcrBlockData(
            text: 'Kolom Kiri Baris 1',
            boundingBox: const Rect.fromLTWH(40, 100, 200, 30),
            lines: [
              OcrLineData(
                text: 'Kolom Kiri Baris 1',
                boundingBox: const Rect.fromLTWH(40, 100, 200, 30),
              ),
            ],
          ),
          // Blok kolom kiri (bawah)
          OcrBlockData(
            text: 'Kolom Kiri Baris 2',
            boundingBox: const Rect.fromLTWH(40, 140, 200, 30),
            lines: [
              OcrLineData(
                text: 'Kolom Kiri Baris 2',
                boundingBox: const Rect.fromLTWH(40, 140, 200, 30),
              ),
            ],
          ),
        ],
        rawText: 'Kolom Kanan Baris 1\nKolom Kiri Baris 1\nKolom Kiri Baris 2',
      );

      final result = TextFormatter.format(doc);
      // Kolom kiri harus dibaca dulu semua baru kolom kanan
      final firstPara = result.paragraphs.first.text;
      expect(firstPara.contains('Kolom Kiri'), true);
      final lastPara = result.paragraphs.last.text;
      expect(lastPara.contains('Kolom Kanan'), true);
    });

    test('5b. Blok kartu tidak dicampur barisnya dengan kartu sebelah', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: 'Kanan satu\\nKanan dua',
            boundingBox: const Rect.fromLTWH(350, 100, 200, 60),
            lines: const [
              OcrLineData(
                text: 'Kanan satu',
                boundingBox: Rect.fromLTWH(350, 100, 200, 20),
              ),
              OcrLineData(
                text: 'Kanan dua',
                boundingBox: Rect.fromLTWH(350, 130, 200, 20),
              ),
            ],
          ),
          OcrBlockData(
            text: 'Kiri satu\\nKiri dua',
            boundingBox: const Rect.fromLTWH(50, 100, 200, 60),
            lines: const [
              OcrLineData(
                text: 'Kiri satu',
                boundingBox: Rect.fromLTWH(50, 100, 200, 20),
              ),
              OcrLineData(
                text: 'Kiri dua',
                boundingBox: Rect.fromLTWH(50, 130, 200, 20),
              ),
            ],
          ),
        ],
        rawText: 'Kanan satu\\nKanan dua\\nKiri satu\\nKiri dua',
      );

      final result = TextFormatter.format(doc);
      expect(result.fullText, contains('Kiri satu\nKiri dua'));
      expect(result.fullText, contains('Kanan satu\nKanan dua'));
      expect(
        result.fullText.indexOf('Kiri satu'),
        lessThan(result.fullText.indexOf('Kanan satu')),
      );
    });

    test('6. Simbol di tepi baris teks OCR dipertahankan', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: '| Teks bersih di tengah ^',
            boundingBox: const Rect.fromLTWH(50, 100, 300, 30),
            lines: [
              OcrLineData(
                text: '| Teks bersih di tengah ^',
                boundingBox: const Rect.fromLTWH(50, 100, 300, 30),
              ),
            ],
          ),
        ],
        rawText: '| Teks bersih di tengah ^',
      );

      final result = TextFormatter.format(doc);
      expect(result.fullText, '| Teks bersih di tengah ^');
    });

    test('7. Pemetaan indeks kata dan paragraf persis dan sinkron', () {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: 'Satu dua tiga',
            boundingBox: const Rect.fromLTWH(50, 100, 200, 25),
            lines: [
              OcrLineData(
                text: 'Satu dua tiga',
                boundingBox: const Rect.fromLTWH(50, 100, 200, 25),
              ),
            ],
          ),
          OcrBlockData(
            text: 'Empat lima',
            boundingBox: const Rect.fromLTWH(50, 200, 200, 25),
            lines: [
              OcrLineData(
                text: 'Empat lima',
                boundingBox: const Rect.fromLTWH(50, 200, 200, 25),
              ),
            ],
          ),
        ],
        rawText: 'Satu dua tiga\nEmpat lima',
      );

      final result = TextFormatter.format(doc);
      final fullText = result.fullText;

      for (final word in result.allWords) {
        final extracted = fullText.substring(word.startIndex, word.endIndex);
        expect(extracted, word.text, reason: 'Word slice harus persis sama');
      }

      for (final para in result.paragraphs) {
        final extracted = fullText.substring(para.startIndex, para.endIndex);
        expect(
          extracted,
          para.text,
          reason: 'Paragraph slice harus persis sama',
        );
      }
    });

    test('8. Fallback teks mentah jika bounding box kosong', () {
      const raw = 'yesterday\ntoday\ntomorrow';
      final result = TextFormatter.formatRawText(raw);

      expect(result.paragraphs.length, 3);
      expect(result.paragraphs[0].text, 'yesterday');
      expect(result.paragraphs[1].text, 'today');
      expect(result.paragraphs[2].text, 'tomorrow');
      expect(result.fullText, raw);
    });

    test(
      '9. Struk belanja menggabungkan baris sejajar kiri-ke-kanan dan menjaga jarak paragraf + TTS',
      () {
        OcrBlockData single(String text, double x, double y, double w, double h) {
          final rect = Rect.fromLTWH(x, y, w, h);
          return OcrBlockData(
            text: text,
            boundingBox: rect,
            lines: [OcrLineData(text: text, boundingBox: rect)],
          );
        }

        // Meniru hasil deteksi per-kotak PaddleOCR pada struk Morning Bakery KBC
        // (docs/aw (2).jpeg), termasuk sedikit kemiringan horizontal.
        final doc = OcrDocumentData(
          blocks: [
            single('Morning Bakery KBC', 190, 180, 280, 28),
            single('(0812 6630 1105)', 215, 220, 230, 26),
            single('jhoni', 295, 330, 70, 26),
            single('Dilayani oleh: Niar', 210, 430, 240, 28),
            // Item 1 (sedikit miring: y=500 -> 498 -> 494)
            single('2', 120, 500, 18, 22),
            single('AIR TAHU', 190, 498, 120, 24),
            single('Rp 24,000', 475, 494, 115, 24),
            single('AIR TAHU DINGIN', 250, 528, 200, 22),
            // Item 2
            single('1', 120, 558, 16, 22),
            single('AIR PUTIH', 190, 556, 125, 24),
            single('Rp 2,000', 488, 552, 102, 24),
            single('PANAS', 250, 586, 85, 22),
            // Subtotal & Tax
            single('Subtotal', 120, 646, 100, 24),
            single('Rp 23,636.36', 445, 642, 145, 24),
            single('Tax 10%', 120, 678, 95, 22),
            single('Rp 2,363.64', 458, 674, 132, 22),
            // Total & Cash
            single('Total', 120, 740, 70, 24),
            single('Rp 26,000', 475, 736, 115, 24),
            single('KBC CASH 2', 120, 774, 140, 24),
            single('Rp 26,000.00', 445, 770, 145, 24),
            // Footer
            single('Self-Order T 326', 180, 845, 300, 40),
            single('260-6-036519', 240, 898, 180, 28),
            single('12/15/2026, 8:07 AM', 200, 938, 260, 28),
          ],
          rawText: '',
        );

        final result = TextFormatter.format(doc);

        expect(result.paragraphs.map((p) => p.text).toList(), [
          'Morning Bakery KBC\n(0812 6630 1105)',
          'jhoni',
          'Dilayani oleh: Niar',
          '2 AIR TAHU Rp 24,000\nAIR TAHU DINGIN\n1 AIR PUTIH Rp 2,000\nPANAS',
          'Subtotal Rp 23,636.36\nTax 10% Rp 2,363.64',
          'Total Rp 26,000\nKBC CASH 2 Rp 26,000.00',
          'Self-Order T 326\n260-6-036519\n12/15/2026, 8:07 AM',
        ]);

        // Pastikan offset seluruh kata & paragraf presisi untuk highlight & TTS
        for (final word in result.allWords) {
          expect(
            result.fullText.substring(word.startIndex, word.endIndex),
            word.text,
          );
        }
        for (final para in result.paragraphs) {
          expect(
            result.fullText.substring(para.startIndex, para.endIndex),
            para.text,
          );
        }

        // Pastikan TTS membacakan satu baris item dalam satu segmen natural
        final segments = TtsSegmentPlanner.plan(
          text: result.fullText,
          formattedResult: result,
          languageMode: TtsLanguageMode.indonesian,
          uiLanguageCode: 'id',
        );
        expect(
          segments.map((s) => s.text.trim()),
          containsAllInOrder([
            'Morning Bakery KBC',
            '(0812 6630 1105)',
            'jhoni',
            'Dilayani oleh: Niar',
            '2 AIR TAHU Rp 24,000',
            'AIR TAHU DINGIN',
            '1 AIR PUTIH Rp 2,000',
            'PANAS',
            'Subtotal Rp 23,636.36',
            'Tax 10% Rp 2,363.64',
            'Total Rp 26,000',
            'KBC CASH 2 Rp 26,000.00',
          ]),
        );
      },
    );
  });
}
