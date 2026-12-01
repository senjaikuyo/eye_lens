import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/playback_clock.dart';

void main() {
  late DateTime now;
  late PlaybackClock clock;

  setUp(() {
    now = DateTime(2026, 1, 1, 12);
    clock = PlaybackClock(now: () => now);
  });

  void advance(int ms) => now = now.add(Duration(milliseconds: ms));

  test('posisi tidak bergerak sebelum jam dimulai', () {
    advance(1500);
    expect(clock.position, Duration.zero);
    expect(clock.isRunning, isFalse);
  });

  test('posisi mengikuti detik nyata saat berjalan', () {
    clock.start();
    advance(1250);
    expect(clock.position, const Duration(milliseconds: 1250));
  });

  test('jam berhenti dan posisi bertahan saat pause', () {
    clock.start();
    advance(2000);
    clock.pause();
    advance(5000);
    expect(clock.position, const Duration(seconds: 2));
    expect(clock.isRunning, isFalse);
  });

  test('start berulang tidak membuat posisi melompat', () {
    clock.start();
    advance(1000);
    clock.start();
    advance(1000);
    expect(clock.position, const Duration(seconds: 2));
  });

  test('seek memindahkan posisi dan melanjutkan dari sana', () {
    clock.start();
    clock.seek(const Duration(seconds: 30));
    advance(500);
    expect(clock.position, const Duration(milliseconds: 30500));
  });

  test('seek saat berhenti tidak memulai jam', () {
    clock.seek(const Duration(seconds: 12));
    advance(3000);
    expect(clock.position, const Duration(seconds: 12));
    expect(clock.isRunning, isFalse);
  });

  test('reset kembali ke awal dan menghentikan jam', () {
    clock.start();
    advance(4000);
    clock.reset();
    expect(clock.position, Duration.zero);
    expect(clock.isRunning, isFalse);
  });

  test('anchor kecil diabaikan', () {
    clock.start();
    advance(1000);
    clock.anchorTo(const Duration(milliseconds: 1200));
    advance(100);
    expect(clock.position, const Duration(milliseconds: 1100));
  });

  test('anchor di depan dikejar perlahan tanpa melompat', () {
    clock.start();
    advance(1000);
    clock.anchorTo(const Duration(milliseconds: 2000));
    advance(1000);
    // 1000 ms pada rate 1.15 -> 1150 ms, belum sampai 2000 ms.
    expect(clock.position, const Duration(milliseconds: 2150));
    expect(clock.position, lessThan(const Duration(milliseconds: 3200)));
  });

  test('anchor di belakang tidak memperlambat jam', () {
    clock.start();
    advance(1000);
    clock.anchorTo(const Duration(milliseconds: 500));
    advance(1000);
    // Jam tetap maju sesuai detik nyata, tidak diperlambat.
    expect(clock.position, const Duration(seconds: 2));
  });

  test('anchor jauh langsung disamakan', () {
    clock.start();
    advance(1000);
    clock.anchorTo(const Duration(seconds: 40));
    expect(clock.position, const Duration(seconds: 40));
    advance(500);
    expect(clock.position, const Duration(milliseconds: 40500));
  });

  test('tick mengembalikan posisi dan mempertahankan laju', () {
    clock.start();
    advance(250);
    expect(clock.tick(), const Duration(milliseconds: 250));
    advance(250);
    expect(clock.tick(), const Duration(milliseconds: 500));
  });

  test('anchor saat berhenti tidak mengubah posisi', () {
    clock.anchorTo(const Duration(seconds: 5));
    expect(clock.position, Duration.zero);
  });
}
