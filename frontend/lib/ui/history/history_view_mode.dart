/// Cara penyajian daftar riwayat pemindaian.
enum HistoryViewMode {
  /// Grid thumbnail hasil pemindaian.
  photo,

  /// Daftar judul hasil OCR beserta waktu pemindaian.
  list;

  static HistoryViewMode fromStorage(String? value) {
    return value == HistoryViewMode.list.name
        ? HistoryViewMode.list
        : HistoryViewMode.photo;
  }

  String get storageValue => name;
}
