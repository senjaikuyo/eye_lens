import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/ui/history/history_view_mode.dart';

/// Menyimpan pilihan tampilan riwayat (foto/daftar) secara lokal.
///
/// Preferensi ini bersifat per perangkat dan tidak disinkronkan ke backend
/// karena hanya memengaruhi cara penyajian, bukan data riwayat.
class HistoryViewPreferences {
  static const String storageKey = 'history_view_mode';

  static final HistoryViewPreferences instance = HistoryViewPreferences();

  final Future<SharedPreferences> Function() _preferencesProvider;

  HistoryViewPreferences({
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
           preferencesProvider ?? SharedPreferences.getInstance;

  Future<HistoryViewMode> load() async {
    try {
      final prefs = await _preferencesProvider();
      return HistoryViewMode.fromStorage(prefs.getString(storageKey));
    } catch (_) {
      return HistoryViewMode.photo;
    }
  }

  Future<void> save(HistoryViewMode mode) async {
    try {
      final prefs = await _preferencesProvider();
      await prefs.setString(storageKey, mode.storageValue);
    } catch (_) {
      // Pilihan tampilan bukan data kritis; abaikan kegagalan penyimpanan.
    }
  }
}
