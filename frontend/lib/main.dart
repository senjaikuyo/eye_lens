import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:eye_lens/app/app.dart';
import 'package:eye_lens/core/services/auth_provider.dart';
import 'package:eye_lens/core/services/database_helper.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/core/services/image_cache_cleanup.dart';
import 'package:eye_lens/core/services/language_provider.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';
import 'package:eye_lens/core/services/sync_coordinator.dart';
import 'package:eye_lens/features/history/logic/history_provider.dart';
import 'package:eye_lens/features/settings/logic/pengaturan_service.dart';
import 'package:eye_lens/features/settings/logic/settings_provider.dart';
import 'package:eye_lens/features/ocr/services/ocr_model_bootstrap.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';

export 'package:eye_lens/app/routes/app_routes.dart' show routeObserver;
export 'package:eye_lens/app/app.dart' show EyeLensApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _configureDesktopDatabase();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // Sesi pengguna dimuat lebih dulu agar scope data lokal (user_id) benar
  // sebelum provider lain membaca database.
  final authProvider = AuthProvider();
  await authProvider.load();

  // Migrasi pengaturan lama dari SharedPreferences sebelum provider membaca
  // SQLite. Kegagalan migrasi tidak boleh mencegah aplikasi dibuka.
  try {
    await PengaturanService.instance.migrateLegacyPreferences();
  } catch (e) {
    debugPrint('Legacy preference migration failed: ${e.runtimeType}');
  }

  // Validasi token tersimpan saat online; saat offline sesi lokal dipertahankan.
  unawaited(authProvider.validateSession());

  final syncCoordinator = SyncCoordinator(
    onConnectivityRestored: authProvider.validateSession,
  );
  syncCoordinator.start();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => HistoryProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ],
      child: const EyeLensApp(),
    ),
  );

  // Pekerjaan startup yang berat (salin model OCR dan pembersihan cache)
  // ditunda sampai frame pertama tampil agar splash tidak tertahan dan
  // sistem tidak menganggap aplikasi gagal menggambar frame awal.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      OcrModelBootstrap.ensureInstalled().catchError((Object error) {
        debugPrint('[OcrModelBootstrap] Gagal menyiapkan model: $error');
      }),
    );
    unawaited(_runStartupCleanup());
  });
}

Future<void> _configureDesktopDatabase() async {
  // sqflite hanya menyediakan implementasi untuk Android/iOS/macOS. Di
  // Linux/Windows, gunakan factory FFI agar databaseFactory global terisi.
  if (!Platform.isLinux && !Platform.isWindows) return;

  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final supportDir = await getApplicationSupportDirectory();
  final databaseDir = Directory(p.join(supportDir.path, 'databases'));
  await databaseDir.create(recursive: true);
  await databaseFactoryFfi.setDatabasesPath(databaseDir.path);
}

Future<void> _runStartupCleanup() async {
  try {
    await OcrService.purgeOrphanedCache();
  } catch (e) {
    debugPrint('OCR cache cleanup error: $e');
  }
  try {
    await ImageCacheCleanup.purgeOrphans();
  } catch (e) {
    debugPrint('Image cache cleanup error: $e');
  }
  try {
    // Foto riwayat yang barisnya sudah terhapus (retensi/hapus manual) atau
    // tertinggal karena aplikasi tertutup di tengah proses ikut dibersihkan.
    final referenced = await DatabaseHelper.instance.getAllFotoPaths();
    await RiwayatPhotoStore.instance.purgeOrphans(referenced);
  } catch (e) {
    debugPrint('Riwayat photo cleanup error: ${e.runtimeType}');
  }
}
