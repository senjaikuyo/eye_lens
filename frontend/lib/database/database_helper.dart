import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'package:eye_lens/models/history_model.dart';

part 'database_schema.dart';
part 'pengaturan_dao.dart';
part 'riwayat_dao.dart';

/// Penyimpanan lokal SQLite (Sqflite) EyeLens dengan isolasi per [user_id].
///
/// Alur Pengaturan & Sinkronisasi (Langkah 4 dari 5):
/// 1. [SettingsScreen] — tampilan pengaturan pengguna
/// 2. [SettingsProvider] / [DisplayPreferencesProvider] — state reaktif UI
/// 3. [PengaturanService] — catat & migrasi preferensi
/// 4. [DatabaseHelper] *(di sini)* — simpan lokal SQLite (skema, riwayat, pengaturan)
/// 5. [SyncService] — sinkronisasi antrean lokal ke backend
class DatabaseHelper extends ChangeNotifier {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  static Database? _database;
  static Completer<Database>? _dbOpenCompleter;

  static DatabaseHelper get instance => _instance;
  factory DatabaseHelper() => _instance;

  DatabaseHelper._internal();

  static const int legacyUserId = -1;
  static const int schemaVersion = 7;

  /// Field pengaturan yang disinkronkan ke backend. `tampilkan_warna_kursor`
  /// sengaja tidak termasuk karena hanya berlaku lokal.
  static const List<String> syncedPengaturanFields = [
    'tema',
    'ukuran_teks',
    'warna_kursor',
    'kontras',
    'otomatis_putar',
    'kecepatan_suara',
    'bahasa_suara',
    'bahasa_aplikasi',
    'mode_pembacaan',
  ];

  int _currentUserId = legacyUserId;
  int get currentUserId => _currentUserId;

  int _scope(int? userId) => userId ?? _currentUserId;

  void _notifyDatabaseChanged() => notifyListeners();

  /// Menetapkan pengguna aktif dan memindahkan data legacy ke [userId].
  Future<void> setCurrentUserId(int userId) async {
    if (_currentUserId == userId) return;
    _currentUserId = userId;
    await reassignLegacyData(userId);
    notifyListeners();
  }

  /// Mengosongkan scope pengguna aktif saat logout.
  void clearCurrentUser() {
    if (_currentUserId == legacyUserId) return;
    _currentUserId = legacyUserId;
    notifyListeners();
  }

  Future<Database> get database {
    final existing = _database;
    if (existing != null) return Future.value(existing);

    final pending = _dbOpenCompleter;
    if (pending != null) return pending.future;

    return _openDatabaseOnce();
  }

  Future<Database> _openDatabaseOnce() {
    final completer = Completer<Database>();
    _dbOpenCompleter = completer;

    _initDatabase()
        .then(
          (db) {
            _database = db;
            if (!completer.isCompleted) completer.complete(db);
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!completer.isCompleted) {
              completer.completeError(error, stackTrace);
            }
          },
        )
        .whenComplete(() => _dbOpenCompleter = null);

    return completer.future;
  }

  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, 'eyelens.db');
    return openDatabase(
      path,
      version: schemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// UUID v4 sederhana tanpa dependensi eksternal.
  static String newClientUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static String get baselineTimestamp =>
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true).toIso8601String();

  static String get baselineFieldTimestamps => jsonEncode({
    for (final field in syncedPengaturanFields) field: baselineTimestamp,
  });

  /// Membaca peta timestamp per field; baris lama memakai [fallback].
  static Map<String, String> decodeFieldTimestamps(
    dynamic raw,
    String? fallback,
  ) {
    final fallbackTime = fallback ?? baselineTimestamp;
    final result = <String, String>{
      for (final field in syncedPengaturanFields) field: fallbackTime,
    };

    final map = _tryDecodeMap(raw);
    if (map == null) return result;

    for (final field in syncedPengaturanFields) {
      final value = map[field];
      if (value is String && DateTime.tryParse(value) != null) {
        result[field] = value;
      }
    }
    return result;
  }

  static Map<dynamic, dynamic>? _tryDecodeMap(dynamic raw) {
    if (raw is Map) return raw;
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String maxTimestamp(Iterable<String> values) {
    DateTime? max;
    String? maxRaw;
    for (final value in values) {
      final parsed = DateTime.tryParse(value);
      if (parsed == null) continue;
      if (max == null || parsed.isAfter(max)) {
        max = parsed;
        maxRaw = value;
      }
    }
    return maxRaw ?? baselineTimestamp;
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
    _dbOpenCompleter = null;
  }
}
