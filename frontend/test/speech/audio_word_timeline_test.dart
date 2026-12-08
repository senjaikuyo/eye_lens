import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';

void main() {
  group('AudioWordTimeline', () {
    const text = 'Harga Rp 150.000 pada 2026.\n\nKeep away from children.';

    final seg0End = text.indexOf('\n');
    final seg1Start = text.indexOf('Keep');

    final timeline = AudioWordTimeline.fromSynthesizedSegments(
      text: text,
      totalDuration: const Duration(milliseconds: 9300),
      segments: [
        SynthesizedSegmentTiming(
          index: 0,
          charStart: 0,
          charEnd: seg0End,
          languageCode: 'id-ID',
          startMs: 0,
          endMs: 6000,
          speechStartMs: 200,
          speechEndMs: 5700,
        ),
        SynthesizedSegmentTiming(
          index: 1,
          charStart: seg1Start,
          charEnd: text.length,
          languageCode: 'en-US',
          startMs: 6300, // 300 ms jeda paragraf eksak
          endMs: 9300,
          speechStartMs: 6450,
          speechEndMs: 9100,
        ),
      ],
    );

    test('indeks karakter selalu monoton maju dan tidak pernah mundur', () {
      var prevChar = 0;
      for (var ms = 0; ms <= 9300; ms += 50) {
        final idx = timeline.charIndexForPosition(Duration(milliseconds: ms));
        expect(
          idx,
          greaterThanOrEqualTo(prevChar),
          reason: 'pada ${ms}ms indeks karakter tidak boleh mundur',
        );
        prevChar = idx;
      }
      expect(
        timeline.charIndexForPosition(const Duration(milliseconds: 9300)),
        text.length,
      );
    });

    test('batas segmen kedua dikunci eksak pada 6450ms (error reset ke 0ms)', () {
      final keepWord = timeline.words.firstWhere((w) => w.word == 'Keep');
      expect(keepWord.startTime, const Duration(milliseconds: 6450));

      final wordAt6500 = timeline.wordAtPosition(
        const Duration(milliseconds: 6500),
      );
      expect(wordAt6500?.word, 'Keep');
      expect(
        timeline.languageCodeAtPosition(const Duration(milliseconds: 3000)),
        'id-ID',
      );
      expect(
        timeline.languageCodeAtPosition(const Duration(milliseconds: 7000)),
        'en-US',
      );
    });

    test('angka besar mendapat bobot ucap lebih panjang dari kata singkat', () {
      final wHarga = timeline.words.firstWhere((w) => w.word == 'Harga');
      final wNominal = timeline.words.firstWhere((w) => w.word == '150.000');
      final wTahun = timeline.words.firstWhere((w) => w.word == '2026.');

      final hargaDur = wHarga.endTime - wHarga.startTime;
      final nominalDur = wNominal.endTime - wNominal.startTime;
      final tahunDur = wTahun.endTime - wTahun.startTime;

      expect(nominalDur, greaterThan(hargaDur));
      expect(tahunDur, greaterThan(hargaDur));
    });

    test('positionForCharIndex dan charIndexForPosition saling konsisten', () {
      for (final word in timeline.words) {
        final pos = timeline.positionForCharIndex(word.charStart);
        expect(pos, word.startTime);
        final resolved = timeline.wordAtPosition(pos);
        expect(resolved?.charStart, word.charStart);
      }
    });

    test('formatDuration menampilkan MM:SS dan H:MM:SS', () {
      expect(AudioWordTimeline.formatDuration(Duration.zero), '00:00');
      expect(
        AudioWordTimeline.formatDuration(const Duration(seconds: 65)),
        '01:05',
      );
      expect(
        AudioWordTimeline.formatDuration(
          const Duration(hours: 1, minutes: 2, seconds: 9),
        ),
        '1:02:09',
      );
    });
  });
}
