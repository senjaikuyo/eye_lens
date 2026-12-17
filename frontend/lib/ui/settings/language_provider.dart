import 'package:flutter/material.dart';

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/services/settings/pengaturan_service.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';

/// Provider bahasa antarmuka aplikasi (`Indonesian` / `English`).
///
/// Alur Pengaturan & Sinkronisasi (Langkah 2 dari 5):
/// 1. [SettingsScreen] — pemilih bahasa aplikasi
/// 2. [LanguageProvider] *(di sini)* — state locale aktif
/// 3. [PengaturanService] — simpan perubahan ke lokal
/// 4. [DatabaseHelper] — simpan di `tbl_pengaturan`
/// 5. [SyncService] — sinkronisasi ke backend
class LanguageProvider extends ChangeNotifier {
  final PengaturanService _pengaturanService;

  ProviderLoadStatus _status = ProviderLoadStatus.loading;
  String _language = 'Indonesian';
  bool _disposed = false;
  late final Future<void> _initialization;

  LanguageProvider({PengaturanService? pengaturanService})
    : _pengaturanService = pengaturanService ?? PengaturanService.instance {
    DatabaseHelper.instance.addListener(_load);
    _initialization = _load();
  }

  ProviderLoadStatus get status => _status;
  Future<void> get initialized => _initialization;
  String get language => _language;
  bool get isIndonesian => _language == 'Indonesian';
  bool get isEnglish => _language == 'English';
  Locale get locale => isIndonesian ? const Locale('id') : const Locale('en');

  Future<void> _load() async {
    try {
      final row = await _pengaturanService.load();
      _language = row['bahasa_aplikasi'] == 'en' ? 'English' : 'Indonesian';
      _status = ProviderLoadStatus.ready;
    } catch (e) {
      debugPrint('[LanguageProvider] _load failed: ${e.runtimeType}');
      _status = ProviderLoadStatus.error;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  void setLanguage(String lang) {
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
    _pengaturanService.recordChange(
      bahasaAplikasi: lang == 'English' ? 'en' : 'id',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    DatabaseHelper.instance.removeListener(_load);
    super.dispose();
  }
}
