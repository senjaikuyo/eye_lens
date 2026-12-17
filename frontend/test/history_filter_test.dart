import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/core/models/history_model.dart';
import 'package:eye_lens/features/history/logic/history_filter.dart';

void main() {
  final now = DateTime(2026, 12, 14, 12, 0);

  HistoryModel buildItem({
    String sumber = 'kamera',
    DateTime? waktu,
    int statusSinkron = 0,
  }) {
    return HistoryModel(
      idRiwayat: 1,
      judul: 'Catatan',
      isiTeks: 'Isi catatan',
      jumlahKata: 2,
      sumber: sumber,
      waktu: (waktu ?? now).toIso8601String(),
      statusSinkron: statusSinkron,
    );
  }

  group('HistoryFilter.matches', () {
    test('tanpa filter menampilkan semua item', () {
      const filter = HistoryFilter();

      expect(filter.isActive, isFalse);
      expect(filter.activeCount, 0);
      expect(filter.matches(buildItem(), now: now), isTrue);
      expect(
        filter.matches(
          buildItem(sumber: 'lainnya', statusSinkron: 1),
          now: now,
        ),
        isTrue,
      );
    });

    test('filter sumber mengenali kamera dan galeri', () {
      const camera = HistoryFilter(source: HistorySourceFilter.camera);
      const gallery = HistoryFilter(source: HistorySourceFilter.gallery);

      expect(camera.matches(buildItem(sumber: 'kamera'), now: now), isTrue);
      expect(camera.matches(buildItem(sumber: 'camera'), now: now), isTrue);
      expect(camera.matches(buildItem(sumber: 'galeri'), now: now), isFalse);
      expect(camera.matches(buildItem(sumber: 'lainnya'), now: now), isFalse);

      expect(gallery.matches(buildItem(sumber: 'galeri'), now: now), isTrue);
      expect(gallery.matches(buildItem(sumber: 'gallery'), now: now), isTrue);
      expect(gallery.matches(buildItem(sumber: 'kamera'), now: now), isFalse);
    });

    test('filter hari ini hanya menerima tanggal yang sama', () {
      const filter = HistoryFilter(date: HistoryDateFilter.today);

      expect(
        filter.matches(
          buildItem(waktu: DateTime(2026, 12, 14, 0, 1)),
          now: now,
        ),
        isTrue,
      );
      expect(
        filter.matches(
          buildItem(waktu: DateTime(2026, 12, 13, 23, 59)),
          now: now,
        ),
        isFalse,
      );
    });

    test('filter 7 hari terakhir menghitung hari kalender', () {
      const filter = HistoryFilter(date: HistoryDateFilter.last7Days);

      expect(
        filter.matches(buildItem(waktu: DateTime(2026, 12, 8, 0, 1)), now: now),
        isTrue,
      );
      expect(
        filter.matches(
          buildItem(waktu: DateTime(2026, 12, 7, 23, 59)),
          now: now,
        ),
        isFalse,
      );
    });

    test('filter 30 hari terakhir menghitung hari kalender', () {
      const filter = HistoryFilter(date: HistoryDateFilter.last30Days);

      expect(
        filter.matches(
          buildItem(waktu: DateTime(2026, 11, 15, 0, 1)),
          now: now,
        ),
        isTrue,
      );
      expect(
        filter.matches(
          buildItem(waktu: DateTime(2026, 11, 14, 23, 59)),
          now: now,
        ),
        isFalse,
      );
    });

    test('filter status sinkronisasi memisahkan is_synch 1 dan 0', () {
      const synced = HistoryFilter(sync: HistorySyncFilter.synced);
      const notSynced = HistoryFilter(sync: HistorySyncFilter.notSynced);

      expect(synced.matches(buildItem(statusSinkron: 1), now: now), isTrue);
      expect(synced.matches(buildItem(statusSinkron: 0), now: now), isFalse);
      expect(notSynced.matches(buildItem(statusSinkron: 0), now: now), isTrue);
      expect(notSynced.matches(buildItem(statusSinkron: 1), now: now), isFalse);
    });

    test('kombinasi filter harus terpenuhi semua', () {
      const filter = HistoryFilter(
        source: HistorySourceFilter.gallery,
        date: HistoryDateFilter.today,
        sync: HistorySyncFilter.synced,
      );

      expect(
        filter.matches(
          buildItem(
            sumber: 'galeri',
            waktu: DateTime(2026, 12, 14, 9),
            statusSinkron: 1,
          ),
          now: now,
        ),
        isTrue,
      );
      expect(
        filter.matches(
          buildItem(
            sumber: 'galeri',
            waktu: DateTime(2026, 12, 14, 9),
            statusSinkron: 0,
          ),
          now: now,
        ),
        isFalse,
      );
    });

    test('activeCount menghitung kategori yang aktif', () {
      expect(
        const HistoryFilter(
          source: HistorySourceFilter.camera,
          date: HistoryDateFilter.today,
        ).activeCount,
        2,
      );
      expect(
        const HistoryFilter(
          source: HistorySourceFilter.gallery,
          date: HistoryDateFilter.last7Days,
          sync: HistorySyncFilter.notSynced,
        ).activeCount,
        3,
      );
    });
  });
}
