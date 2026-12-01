import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/playback_progress_estimator.dart';

void main() {
  group('PlaybackProgressEstimator', () {
    PlaybackProgressEstimator make({
      int textLength = 200,
      Duration initialTotal = const Duration(seconds: 9),
    }) {
      return PlaybackProgressEstimator(
        textLength: textLength,
        initialTotal: initialTotal,
      );
    }

    test('memakai total awal sebelum ada pengukuran', () {
      final estimator = make();
      expect(estimator.total, const Duration(seconds: 9));
      expect(estimator.charsPerSecond, isNull);
    });

    test('sampel terlalu awal diabaikan', () {
      final estimator = make();
      estimator.observe(
        elapsed: const Duration(milliseconds: 300),
        charIndex: 20,
      );
      expect(estimator.total, const Duration(seconds: 9));
      expect(estimator.charsPerSecond, isNull);
    });

    test('sampel dengan sedikit karakter diabaikan', () {
      final estimator = make();
      estimator.observe(elapsed: const Duration(seconds: 5), charIndex: 3);
      expect(estimator.charsPerSecond, isNull);
      expect(estimator.total, const Duration(seconds: 9));
    });

    test('proyeksi memanjangkan total saat laju bicara lebih lambat', () {
      final estimator = make();
      // 2 detik untuk 20 karakter = 10 karakter/detik.
      // 200 karakter / 10 = 20 detik, jauh di atas tebakan awal 9 detik.
      estimator.observe(elapsed: const Duration(seconds: 2), charIndex: 20);

      expect(estimator.total, greaterThan(const Duration(seconds: 9)));
      expect(estimator.total.inSeconds, inInclusiveRange(15, 25));
    });

    test('total tidak pernah menyusut walau sampel kemudian lebih cepat', () {
      final estimator = make();
      estimator.observe(elapsed: const Duration(seconds: 2), charIndex: 20);
      final first = estimator.total;

      // Sampel berikutnya mengesankan laju jauh lebih cepat.
      estimator.observe(elapsed: const Duration(seconds: 3), charIndex: 190);

      expect(estimator.total, greaterThanOrEqualTo(first));
    });

    test('laju ekstrem dibatasi agar proyeksi tidak liar', () {
      final slow = make();
      slow.observe(elapsed: const Duration(seconds: 30), charIndex: 1);
      // 1 karakter dalam 30 detik = 0.03 karakter/detik, jauh di bawah batas.
      expect(slow.total.inMinutes, lessThan(60));

      final fast = make(textLength: 5000);
      fast.observe(elapsed: const Duration(seconds: 1), charIndex: 5000);
      expect(fast.total, greaterThan(Duration.zero));
      expect(fast.total.inSeconds, lessThanOrEqualTo(2500));
    });

    test('sampel dengan indeks di luar teks diabaikan', () {
      final estimator = make();
      estimator.observe(elapsed: const Duration(seconds: 5), charIndex: 0);
      estimator.observe(elapsed: const Duration(seconds: 5), charIndex: -3);
      estimator.observe(elapsed: const Duration(seconds: 5), charIndex: 9999);
      expect(estimator.charsPerSecond, isNull);
      expect(estimator.total, const Duration(seconds: 9));
    });

    test('progres ditahan di bawah 1.0 selama masih diputar', () {
      final estimator = make(initialTotal: const Duration(seconds: 10));
      final progress = estimator.progressFor(
        const Duration(seconds: 10),
        isPlaying: true,
      );
      expect(progress, lessThan(1.0));
      expect(progress, greaterThan(0.99));
    });

    test('progres mencapai 1.0 setelah selesai', () {
      final estimator = make(initialTotal: const Duration(seconds: 10));
      expect(
        estimator.progressFor(const Duration(seconds: 10), isPlaying: false),
        1.0,
      );
    });

    test('progres di awal bernilai nol', () {
      final estimator = make();
      expect(estimator.progressFor(Duration.zero, isPlaying: true), 0.0);
    });

    test('posisi tidak melewati total', () {
      final estimator = make(initialTotal: const Duration(seconds: 10));
      expect(
        estimator.clampPosition(const Duration(seconds: 30)),
        const Duration(seconds: 10),
      );
      expect(
        estimator.clampPosition(const Duration(seconds: 4)),
        const Duration(seconds: 4),
      );
    });

    test('teks kosong tidak menghasilkan proyeksi', () {
      final estimator = make(textLength: 0);
      estimator.observe(elapsed: const Duration(seconds: 2), charIndex: 5);
      expect(estimator.charsPerSecond, isNull);
      expect(estimator.total, const Duration(seconds: 9));
    });

    test('kalibrasi total penuh tidak menurunkan nilai yang sudah besar', () {
      final estimator = make();
      estimator.observe(elapsed: const Duration(seconds: 2), charIndex: 20);
      final before = estimator.total;

      estimator.calibrateTotal(const Duration(seconds: 5));
      expect(estimator.total, before);

      estimator.calibrateTotal(const Duration(minutes: 3));
      expect(estimator.total, const Duration(minutes: 3));
    });
  });
}
