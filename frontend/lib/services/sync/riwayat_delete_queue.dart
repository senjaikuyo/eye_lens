import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Antrean penghapusan riwayat yang belum diteruskan ke server, per pengguna.
///
/// Tanpa antrean ini, riwayat yang dihapus saat offline akan terunduh lagi.
class RiwayatDeleteQueue {
  const RiwayatDeleteQueue._();

  /// Penanda "hapus semua riwayat".
  static const String all = '*';

  static String _key(int userId) => 'riwayat_pending_delete_$userId';

  static Future<Set<String>> read(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_key(userId)) ?? const <String>[]).toSet();
    } catch (e) {
      debugPrint('[RiwayatDeleteQueue] Gagal membaca: ${e.runtimeType}');
      return <String>{};
    }
  }

  static Future<void> add(int userId, String entry) async {
    if (entry.isEmpty) return;
    await _write(userId, (await read(userId))..add(entry));
  }

  static Future<void> remove(int userId, String entry) async {
    await _write(userId, (await read(userId))..remove(entry));
  }

  static Future<void> _write(int userId, Set<String> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key(userId), entries.toList());
    } catch (e) {
      debugPrint('[RiwayatDeleteQueue] Gagal menyimpan: ${e.runtimeType}');
    }
  }
}
