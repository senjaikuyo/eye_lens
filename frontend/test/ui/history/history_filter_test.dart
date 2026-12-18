import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/ui/history/history_filter.dart';

void main() {
  final now = DateTime(2026, 12, 18, 9, 0);

  group('HistoryTimeFilter.matches', () {
    test('all menampilkan semua item', () {
      expect(
        HistoryTimeFilter.all.matches(DateTime(2020, 1, 1), now: now),
        isTrue,
      );
      expect(
        HistoryTimeFilter.all.matches(DateTime(2030, 1, 1), now: now),
        isTrue,
      );
    });

    test('today hanya menerima tanggal yang sama sampai waktu sekarang', () {
      expect(
        HistoryTimeFilter.today.matches(DateTime(2026, 12, 18, 0, 1), now: now),
        isTrue,
      );
      expect(
        HistoryTimeFilter.today.matches(
          DateTime(2026, 12, 17, 23, 59),
          now: now,
        ),
        isFalse,
      );
      expect(
        HistoryTimeFilter.today.matches(DateTime(2026, 12, 18, 9, 1), now: now),
        isFalse,
      );
    });

    test('thisWeek dihitung Senin sampai sekarang', () {
      // 18 Desember 2026 adalah hari Jumat; Senin minggu ini = 14 Desember.
      expect(
        HistoryTimeFilter.thisWeek.matches(
          DateTime(2026, 12, 14, 0, 0),
          now: now,
        ),
        isTrue,
      );
      expect(
        HistoryTimeFilter.thisWeek.matches(
          DateTime(2026, 12, 13, 23, 59),
          now: now,
        ),
        isFalse,
      );
      expect(
        HistoryTimeFilter.thisWeek.matches(
          DateTime(2026, 12, 18, 9, 0),
          now: now,
        ),
        isTrue,
      );
      expect(
        HistoryTimeFilter.thisWeek.matches(
          DateTime(2026, 12, 19, 0, 0),
          now: now,
        ),
        isFalse,
      );
    });

    test('thisMonth dihitung tanggal 1 sampai sekarang', () {
      expect(
        HistoryTimeFilter.thisMonth.matches(
          DateTime(2026, 12, 1, 0, 1),
          now: now,
        ),
        isTrue,
      );
      expect(
        HistoryTimeFilter.thisMonth.matches(
          DateTime(2026, 11, 30, 23, 59),
          now: now,
        ),
        isFalse,
      );
      expect(
        HistoryTimeFilter.thisMonth.matches(
          DateTime(2026, 12, 18, 9, 1),
          now: now,
        ),
        isFalse,
      );
    });

    test('thisMonth bekerja pada pergantian tahun', () {
      final january = DateTime(2026, 1, 5, 10, 0);

      expect(
        HistoryTimeFilter.thisMonth.matches(
          DateTime(2026, 1, 1, 0, 0),
          now: january,
        ),
        isTrue,
      );
      expect(
        HistoryTimeFilter.thisMonth.matches(
          DateTime(2025, 12, 31, 23, 59),
          now: january,
        ),
        isFalse,
      );
    });
  });
}
