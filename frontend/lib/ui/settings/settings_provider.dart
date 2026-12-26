import 'package:flutter/foundation.dart';

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/services/settings/pengaturan_service.dart';

/// Status pemuatan preferensi dari SQLite.
enum ProviderLoadStatus { loading, ready, error }

/// Provider preferensi umum (`autoPlayAudio`) yang bersumber dari `tbl_pengaturan`.
///
/// Alur Pengaturan & Sinkronisasi (Langkah 2 dari 5):
/// 1. [SettingsScreen] — tampilan pengaturan pengguna
/// 2. [SettingsProvider] *(di sini)* — state reaktif preferensi audio
/// 3. [PengaturanService] — catat & migrasi preferensi
/// 4. [DatabaseHelper] — simpan lokal SQLite
/// 5. [SyncService] — sinkronisasi ke backend
class SettingsProvider extends ChangeNotifier {
  final PengaturanService _pengaturanService;

  ProviderLoadStatus _status = ProviderLoadStatus.loading;
  bool _autoPlayAudio = true;
  String _modePembacaan = 'offline';
  bool _disposed = false;
  late final Future<void> _initialization;

  SettingsProvider({PengaturanService? pengaturanService})
    : _pengaturanService = pengaturanService ?? PengaturanService.instance {
    DatabaseHelper.instance.addListener(_load);
    _initialization = _load();
  }

  ProviderLoadStatus get status => _status;
  Future<void> get initialized => _initialization;
  bool get autoPlayAudio => _autoPlayAudio;
  String get modePembacaan => _modePembacaan;
  bool get isLoaded => _status != ProviderLoadStatus.loading;

  @override
  void dispose() {
    _disposed = true;
    DatabaseHelper.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await _pengaturanService.load();
      _autoPlayAudio = ((row['otomatis_putar'] as num?)?.toInt() ?? 1) != 0;
      _modePembacaan = (row['mode_pembacaan'] as String?) ?? 'offline';
      _status = ProviderLoadStatus.ready;
    } catch (e) {
      debugPrint('[SettingsProvider] _load failed: ${e.runtimeType}');
      _status = ProviderLoadStatus.error;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  /// Mengubah status sakelar auto-play dan menyimpannya ke `tbl_pengaturan`.
  Future<void> setAutoPlayAudio(bool val) async {
    if (_autoPlayAudio == val) return;
    _autoPlayAudio = val;
    notifyListeners();
    await _pengaturanService.recordChange(otomatisPutar: val ? 1 : 0);
  }

    /// Mengubah mode pembacaan OCR dan menyimpannya ke SQLite.
  Future<void> setModePembacaan(String mode) async {
    if (!['offline', 'otomatis'].contains(mode)) return;
    if (_modePembacaan == mode) return;

    _modePembacaan = mode;
    notifyListeners();

    await _pengaturanService.recordChange(
      modePembacaan: mode,
    );
  }
}
