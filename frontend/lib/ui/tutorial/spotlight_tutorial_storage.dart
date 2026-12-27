import 'package:shared_preferences/shared_preferences.dart';

/// Penanda tutorial spotlight sudah selesai/dilewati, disimpan lokal di HP.
/// Gagal baca/simpan atau data rusak tidak boleh membuat aplikasi ngebug:
/// baca gagal dianggap belum pernah, simpan gagal diabaikan.
class SpotlightTutorialStorage {
  static const String seenKey = 'spotlight_tutorial_seen_v1';

  /// Sekali per sesi proses, walau penyimpanan gagal.
  static bool sessionShown = false;

  final Future<SharedPreferences> Function() _prefsProvider;

  SpotlightTutorialStorage({
    Future<SharedPreferences> Function()? prefsProvider,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance;

  Future<bool> shouldShow() async {
    if (sessionShown) return false;
    try {
      final prefs = await _prefsProvider();
      return prefs.getBool(seenKey) != true;
    } catch (_) {
      return true;
    }
  }

  Future<void> markSeen() async {
    sessionShown = true;
    try {
      final prefs = await _prefsProvider();
      await prefs.setBool(seenKey, true);
    } catch (_) {
      // Diabaikan: sessionShown tetap mencegah tampil lagi sesi ini.
    }
  }
}
