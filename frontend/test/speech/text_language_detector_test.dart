import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/text_language_detector.dart';

void main() {
  group('TextLanguageDetector.detect', () {
    test('mendeteksi kalimat Bahasa Indonesia dengan akurat', () {
      final result = TextLanguageDetector.detect(
        'Simpan di tempat yang sejuk dan kering, jauhkan dari jangkauan anak-anak.',
      );
      expect(result.languageCode, TextLanguageDetector.indonesianCode);
      expect(result.isMixed, isFalse);
    });

    test('mendeteksi kalimat Bahasa Inggris dengan akurat', () {
      final result = TextLanguageDetector.detect(
        'Store in a cool and dry place. Keep out of reach of children.',
      );
      expect(result.languageCode, TextLanguageDetector.englishCode);
      expect(result.isMixed, isFalse);
    });

    test('mendeteksi kontraksi Bahasa Inggris', () {
      final result = TextLanguageDetector.detect(
        "Don't take more than the recommended dosage.",
      );
      expect(result.languageCode, TextLanguageDetector.englishCode);
    });

    test('mengembalikan null untuk angka, kode obat, dan teks ambigu', () {
      expect(TextLanguageDetector.detect('Paracetamol 500mg').languageCode, isNull);
      expect(TextLanguageDetector.detect('EXP 12/2027').languageCode, isNull);
      expect(TextLanguageDetector.detect('Rp 25.000').languageCode, isNull);
      expect(TextLanguageDetector.detect('   ').languageCode, isNull);
    });

    test('resolveLanguage memakai fallback bila teks ambigu', () {
      expect(
        TextLanguageDetector.resolveLanguage(
          'Paracetamol 500mg',
          fallbackLanguageCode: TextLanguageDetector.englishCode,
        ),
        TextLanguageDetector.englishCode,
      );
      expect(
        TextLanguageDetector.resolveLanguage(
          'EXP 08/2028',
          fallbackLanguageCode: TextLanguageDetector.indonesianCode,
        ),
        TextLanguageDetector.indonesianCode,
      );
    });
  });

  group('TextLanguageDetector.splitIntoLanguageSegments', () {
    test('memecah paragraf campuran label kemasan obat dan menjaga offset eksak', () {
      const text =
          'Keep out of reach of children.\nJauhkan dari jangkauan anak-anak.';
      final segments = TextLanguageDetector.splitIntoLanguageSegments(
        text,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, 2);
      expect(segments[0].languageCode, TextLanguageDetector.englishCode);
      expect(segments[0].startOffset, 0);
      expect(segments[1].languageCode, TextLanguageDetector.indonesianCode);
      expect(segments[1].startOffset, segments[0].endOffset);
      expect(segments.map((s) => s.text).join(), text);
    });

    test('mengembalikan 1 segmen utuh untuk paragraf satu bahasa', () {
      const text =
          'Aturan pakai untuk dewasa adalah tiga kali sehari sesudah makan. '
          'Bila keluhan berlanjut segera hubungi dokter.';
      final segments = TextLanguageDetector.splitIntoLanguageSegments(
        text,
        fallbackLanguageCode: TextLanguageDetector.englishCode,
      );

      expect(segments.length, 1);
      expect(segments.first.languageCode, TextLanguageDetector.indonesianCode);
      expect(segments.first.startOffset, 0);
      expect(segments.first.text, text);
    });
  });
}
