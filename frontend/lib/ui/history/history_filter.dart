/// Filter waktu pada halaman riwayat pemindaian.
///
/// [all] menampilkan seluruh riwayat, sedangkan [today], [thisWeek], dan
/// [thisMonth] memakai kalender lokal: minggu berjalan dimulai hari Senin dan
/// bulan berjalan dimulai tanggal 1.
enum HistoryTimeFilter { all, today, thisWeek, thisMonth }

extension HistoryTimeFilterMatching on HistoryTimeFilter {
  /// True bila [dateTime] masuk dalam rentang filter pada [now].
  ///
  /// Riwayat bertanggal di masa depan tidak pernah dianggap cocok agar data
  /// yang rusak tidak muncul pada filter "Hari ini"/"Minggu ini"/"Bulan ini".
  bool matches(DateTime dateTime, {DateTime? now}) {
    if (this == HistoryTimeFilter.all) return true;

    final reference = (now ?? DateTime.now()).toLocal();
    final value = dateTime.toLocal();
    if (value.isAfter(reference)) return false;

    final start = switch (this) {
      HistoryTimeFilter.all => null,
      HistoryTimeFilter.today => _startOfDay(reference),
      HistoryTimeFilter.thisWeek => _startOfWeek(reference),
      HistoryTimeFilter.thisMonth => _startOfMonth(reference),
    };
    return start == null || !value.isBefore(start);
  }

  static DateTime _startOfDay(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static DateTime _startOfWeek(DateTime value) {
    final today = _startOfDay(value);
    return today.subtract(Duration(days: today.weekday - 1));
  }

  static DateTime _startOfMonth(DateTime value) {
    return DateTime(value.year, value.month, 1);
  }
}
