import 'package:eye_lens/core/models/history_model.dart';

/// Filter sumber pemindaian pada halaman riwayat.
enum HistorySourceFilter { all, camera, gallery }

/// Filter rentang waktu pada halaman riwayat.
///
/// Rentang dihitung per hari kalender lokal, termasuk hari ini.
enum HistoryDateFilter { all, today, last7Days, last30Days }

/// Filter status sinkronisasi pada halaman riwayat.
enum HistorySyncFilter { all, synced, notSynced }

/// Kombinasi filter yang diterapkan pada daftar riwayat.
///
/// Filter dijalankan di memori karena daftar lokal dibatasi maksimal 50 baris
/// oleh trigger `trg_limit_riwayat_50` pada tabel `tbl_riwayat`.
class HistoryFilter {
  final HistorySourceFilter source;
  final HistoryDateFilter date;
  final HistorySyncFilter sync;

  const HistoryFilter({
    this.source = HistorySourceFilter.all,
    this.date = HistoryDateFilter.all,
    this.sync = HistorySyncFilter.all,
  });

  bool get isActive =>
      source != HistorySourceFilter.all ||
      date != HistoryDateFilter.all ||
      sync != HistorySyncFilter.all;

  int get activeCount {
    var count = 0;
    if (source != HistorySourceFilter.all) count++;
    if (date != HistoryDateFilter.all) count++;
    if (sync != HistorySyncFilter.all) count++;
    return count;
  }

  HistoryFilter copyWith({
    HistorySourceFilter? source,
    HistoryDateFilter? date,
    HistorySyncFilter? sync,
  }) {
    return HistoryFilter(
      source: source ?? this.source,
      date: date ?? this.date,
      sync: sync ?? this.sync,
    );
  }

  bool matches(HistoryModel item, {DateTime? now}) {
    return _matchesSource(item.sumber) &&
        _matchesDate(item.waktuDateTime, now ?? DateTime.now()) &&
        _matchesSync(item.statusSinkron);
  }

  bool _matchesSource(String sumber) {
    final normalized = sumber.toLowerCase();
    switch (source) {
      case HistorySourceFilter.all:
        return true;
      case HistorySourceFilter.camera:
        return normalized.contains('kamera') || normalized.contains('camera');
      case HistorySourceFilter.gallery:
        return normalized.contains('galeri') || normalized.contains('gallery');
    }
  }

  bool _matchesDate(DateTime waktu, DateTime now) {
    final localWaktu = waktu.toLocal();
    final today = _startOfDay(now.toLocal());

    switch (date) {
      case HistoryDateFilter.all:
        return true;
      case HistoryDateFilter.today:
        return localWaktu.year == today.year &&
            localWaktu.month == today.month &&
            localWaktu.day == today.day;
      case HistoryDateFilter.last7Days:
        return !localWaktu.isBefore(today.subtract(const Duration(days: 6)));
      case HistoryDateFilter.last30Days:
        return !localWaktu.isBefore(today.subtract(const Duration(days: 29)));
    }
  }

  bool _matchesSync(int statusSinkron) {
    switch (sync) {
      case HistorySyncFilter.all:
        return true;
      case HistorySyncFilter.synced:
        return statusSinkron == 1;
      case HistorySyncFilter.notSynced:
        return statusSinkron != 1;
    }
  }

  static DateTime _startOfDay(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  @override
  bool operator ==(Object other) {
    return other is HistoryFilter &&
        other.source == source &&
        other.date == date &&
        other.sync == sync;
  }

  @override
  int get hashCode => Object.hash(source, date, sync);
}
