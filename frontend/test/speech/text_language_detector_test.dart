import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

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

    test('mendeteksi frasa dan judul pendek Bahasa Inggris tanpa stopwords', () {
      for (final phrase in const [
        'Software Development',
        'User Interface',
        'Privacy Policy',
        'Cloud Computing',
        'Customer Service',
        'Hardware Architecture',
        'Project Manager',
      ]) {
        final result = TextLanguageDetector.detect(phrase);
        expect(
          result.languageCode,
          TextLanguageDetector.englishCode,
          reason: 'Frasa "$phrase" seharusnya terdeteksi en-US',
        );
      }
    });

    test('tidak salah deteksi kata serapan dan judul Bahasa Indonesia sebagai Inggris', () {
      for (final phrase in const [
        'Kantor Pos',
        'Dokter Spesialis',
        'Daftar Harga',
        'Stasiun Gambir',
        'Klinik Pratama',
        'Informasi Layanan',
        'Apotek Utama',
      ]) {
        final result = TextLanguageDetector.detect(phrase);
        expect(
          result.languageCode,
          TextLanguageDetector.indonesianCode,
          reason: 'Frasa "$phrase" seharusnya tetap terdeteksi id-ID',
        );
      }
    });

    test('memecah judul pendek 2 baris bilingual tanpa perlu skor >= 4.0', () {
      const text = 'Software Development\nPengembangan Aplikasi';
      final segments = TextLanguageDetector.splitIntoLanguageSegments(
        text,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, 2);
      expect(segments[0].languageCode, TextLanguageDetector.englishCode);
      expect(segments[1].languageCode, TextLanguageDetector.indonesianCode);
      expect(segments.map((s) => s.text).join(), text);
    });

    test('memecah format kurung dan garis miring bilingual secara presisi', () {
      const parenText = 'Pengembangan Perangkat Lunak (Software Development)';
      final parenSegs = TextLanguageDetector.splitIntoLanguageSegments(
        parenText,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );
      expect(parenSegs.length, 2);
      expect(parenSegs[0].languageCode, TextLanguageDetector.indonesianCode);
      expect(parenSegs[1].languageCode, TextLanguageDetector.englishCode);
      expect(parenSegs.map((s) => s.text).join(), parenText);

      const slashText = 'Aturan Pakai / Directions';
      final slashSegs = TextLanguageDetector.splitIntoLanguageSegments(
        slashText,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );
      expect(slashSegs.length, 2);
      expect(slashSegs[0].languageCode, TextLanguageDetector.indonesianCode);
      expect(slashSegs[1].languageCode, TextLanguageDetector.englishCode);
      expect(slashSegs.map((s) => s.text).join(), slashText);
    });

    test('tidak memecah tanggal atau keterangan kurung satu bahasa', () {
      const dateText = 'Tanggal 12/08/2026';
      final dateSegs = TextLanguageDetector.splitIntoLanguageSegments(
        dateText,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );
      expect(dateSegs.length, 1);
      expect(dateSegs.first.languageCode, TextLanguageDetector.indonesianCode);

      const addressText = 'Jalan Sudirman (Depan Pasar)';
      final addrSegs = TextLanguageDetector.splitIntoLanguageSegments(
        addressText,
        fallbackLanguageCode: TextLanguageDetector.indonesianCode,
      );
      expect(addrSegs.length, 1);
      expect(addrSegs.first.languageCode, TextLanguageDetector.indonesianCode);
    });
  });

  test('TtsSegmentPlanner memakai bahasa dominan dokumen untuk judul awal yang ambigu', () {
    const doc =
        'ACME-2026\n\n'
        'Store in a cool and dry place away from direct sunlight.';
    final segments = TtsSegmentPlanner.plan(
      text: doc,
      languageMode: TtsLanguageMode.auto,
      uiLanguageCode: TextLanguageDetector.indonesianCode,
    );

    expect(segments, isNotEmpty);
    expect(segments.first.text.trim(), 'ACME-2026');
    expect(segments.first.languageCode, TextLanguageDetector.englishCode);
  });
}
