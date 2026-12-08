import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_segment_planner.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

void main() {
  group('TtsSegmentPlanner', () {
    test('menjaga offset karakter eksak terhadap teks sumber', () {
      const raw =
          'Harga obat ini Rp 150.000 pada tanggal 12-08-2026. '
          'Menurut dr. Budi di Jl. Sudirman, diminum 3,5 ml sesudah makan.\n\n'
          'Store in a cool dry place away from direct sunlight. Keep out of reach of children.';
      final formatted = TextFormatter.formatRawText(raw);

      final segments = TtsSegmentPlanner.plan(
        text: formatted.fullText,
        formattedResult: formatted,
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments, isNotEmpty);
      for (var i = 0; i < segments.length; i++) {
        final seg = segments[i];
        expect(seg.index, i);
        expect(
          formatted.fullText.substring(seg.charStart, seg.charEnd),
          seg.text,
          reason: 'segmen #$i harus memiliki offset eksak',
        );
      }
    });

    test('tidak memecah angka desimal/ribuan atau singkatan dr. dan Jl.', () {
      const text = 'Harga Rp 150.000 di Jl. Merdeka oleh dr. Andi adalah 3.5 liter.';
      final segments = TtsSegmentPlanner.plan(
        text: text,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, 1);
      expect(segments.first.text, text);
    });

    test('memberi jeda 300ms antar paragraf tetapi 0ms di segmen terakhir', () {
      const raw = 'Paragraf pertama satu kalimat.\n\nParagraf kedua juga satu kalimat.';
      final formatted = TextFormatter.formatRawText(raw);
      final segments = TtsSegmentPlanner.plan(
        text: formatted.fullText,
        formattedResult: formatted,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, 2);
      expect(segments[0].pauseAfterMs, TextFormatterConfig.paragraphPauseMs);
      expect(segments[1].pauseAfterMs, 0);
    });

    test('memecah kalimat panjang menjadi klausa pendek untuk akurasi highlight', () {
      const longSentence =
          'Untuk menjaga kesehatan mata setiap hari, kita perlu mengatur pencahayaan ruangan dengan baik, '
          'beristirahat sejenak setiap dua puluh menit saat menatap layar, dan memeriksakan mata secara berkala ke dokter.';
      final segments = TtsSegmentPlanner.plan(
        text: longSentence,
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, greaterThanOrEqualTo(2));
      for (final seg in segments) {
        expect(longSentence.substring(seg.charStart, seg.charEnd), seg.text);
        expect(seg.text.length, lessThanOrEqualTo(TtsSegmentPlanner.maxHardChars));
      }
    });

    test('mendeteksi segmen bilingual ID dan EN pada mode auto', () {
      const raw =
          'Simpan obat ini di tempat sejuk dan kering.\n\n'
          'Keep this medicine in a cool and dry place.';
      final formatted = TextFormatter.formatRawText(raw);

      final segments = TtsSegmentPlanner.plan(
        text: formatted.fullText,
        formattedResult: formatted,
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: TextLanguageDetector.indonesianCode,
      );

      expect(segments.length, 2);
      expect(segments[0].languageCode, TextLanguageDetector.indonesianCode);
      expect(segments[1].languageCode, TextLanguageDetector.englishCode);
    });
  });
}
