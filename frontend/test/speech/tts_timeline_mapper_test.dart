import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/tts_timeline_mapper.dart';

void main() {
  const text = 'Halo dunia. Ini contoh teks yang cukup panjang untuk diuji.';

  test('durasi dihitung dari jumlah kata dan tanda baca', () {
    final timeline = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    expect(timeline.isEmpty, isFalse);
    expect(timeline.totalDuration, greaterThan(Duration.zero));
  });

  test('kecepatan lebih tinggi mempersingkat durasi', () {
    final normal = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    final fast = TtsTimelineMapper(text: text, speedMultiplier: 2.0);
    expect(fast.totalDuration, lessThan(normal.totalDuration));
  });

  test('durasi per karakter naik seiring posisi teks', () {
    final timeline = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    final start = timeline.durationForCharIndex(0);
    final middle = timeline.durationForCharIndex(text.length ~/ 2);
    final end = timeline.durationForCharIndex(text.length);
    expect(start, Duration.zero);
    expect(middle, greaterThan(start));
    expect(end, greaterThan(middle));
  });

  test('indeks karakter dan durasi saling konsisten', () {
    final timeline = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    for (final charIndex in [10, 20, 30, 40]) {
      final duration = timeline.durationForCharIndex(charIndex);
      final backToChar = timeline.charIndexForDuration(duration);
      expect(
        backToChar,
        closeTo(charIndex, 8),
        reason: 'charIndex $charIndex harus kembali ke sekitar posisi awal',
      );
    }
  });

  test('progres dan durasi saling membalikkan', () {
    final timeline = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    for (final progress in [0.0, 0.25, 0.5, 0.75, 1.0]) {
      final duration = timeline.durationForProgress(progress);
      expect(timeline.progressForDuration(duration), closeTo(progress, 0.05));
    }
  });

  test('karakter per detik yang diukur mengubah total durasi', () {
    final slow = TtsTimelineMapper(
      text: text,
      speedMultiplier: 1.0,
      charsPerSecond: 7.0,
    );
    final normal = TtsTimelineMapper(text: text, speedMultiplier: 1.0);
    expect(slow.totalDuration, greaterThan(normal.totalDuration));
  });

  test('teks kosong menghasilkan timeline kosong', () {
    final timeline = TtsTimelineMapper(text: '   ', speedMultiplier: 1.0);
    expect(timeline.isEmpty, isTrue);
    expect(timeline.totalDuration, Duration.zero);
  });
}
