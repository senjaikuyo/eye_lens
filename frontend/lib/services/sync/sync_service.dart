import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/services/sync/riwayat_delete_queue.dart';
import 'package:eye_lens/services/sync/sync_pengaturan_reconciler.dart';

/// Status siklus sinkronisasi data lokal ke backend.
enum SyncStatus { idle, syncing, offline, failed }

/// Hasil satu kali percobaan sinkronisasi.
class SyncResult {
  final bool success;
  final int syncedCount;
  final bool settingsSynced;
  final String? message;

  const SyncResult({
    required this.success,
    this.syncedCount = 0,
    this.settingsSynced = false,
    this.message,
  });
}

/// Mengirim data lokal (pengaturan & riwayat) yang belum tersinkron ke backend.
///
/// Alur Pengaturan & Sinkronisasi (Langkah 5 dari 5):
/// 1. [SettingsScreen] — tampilan pengaturan pengguna
/// 2. [SettingsProvider] / [DisplayPreferencesProvider] — state reaktif UI
/// 3. [PengaturanService] — catat & migrasi preferensi
/// 4. [DatabaseHelper] — simpan antrean lokal SQLite
/// 5. [SyncService] *(di sini)* — push & rekonsiliasi data ke backend Laravel
class SyncService {
  static const int maxRiwayatPerBatch = 100;
  static final SyncService instance = SyncService();

  static SyncStatus _status = SyncStatus.idle;
  static bool _resyncRequested = false;

  final DatabaseHelper _dbHelper;
  final AuthService _authService;
  final http.Client _client;
  final Connectivity _connectivity;
  late final SyncPengaturanReconciler _reconciler;

  SyncService({
    DatabaseHelper? dbHelper,
    AuthService? authService,
    http.Client? client,
    Connectivity? connectivity,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _authService = authService ?? AuthService(),
       _client = client ?? http.Client(),
       _connectivity = connectivity ?? Connectivity() {
    _reconciler = SyncPengaturanReconciler(
      dbHelper: _dbHelper,
      client: _client,
    );
  }

  SyncStatus get status => _status;
  bool get isSyncing => _status == SyncStatus.syncing;

  Future<bool> isOnline() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return results.any((result) => result != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  /// Satu siklus sinkronisasi: pengaturan (PUT) lalu riwayat (POST).
  Future<SyncResult> syncPending() async {
    if (AuthService.isStaticLogin) {
      return const SyncResult(
        success: true,
        message: 'Mode statis offline aktif',
      );
    }
    if (isSyncing) {
      _resyncRequested = true;
      return const SyncResult(
        success: false,
        message: 'Sinkronisasi sedang berlangsung',
      );
    }

    _status = SyncStatus.syncing;
    _resyncRequested = false;

    try {
      return await _executeSyncCycle();
    } on TimeoutException {
      _status = SyncStatus.failed;
      return const SyncResult(success: false, message: 'Permintaan timeout');
    } on http.ClientException {
      _status = SyncStatus.offline;
      return const SyncResult(success: false, message: 'Koneksi terputus');
    } catch (e) {
      _status = SyncStatus.failed;
      debugPrint('Sinkronisasi gagal: ${e.runtimeType}');
      return const SyncResult(success: false, message: 'Sinkronisasi gagal');
    } finally {
      _finishSyncCycle();
    }
  }

  Future<SyncResult> _executeSyncCycle() async {
    final session = await _authService.getSession();
    final token = session?.token;
    final userId = session?.userId;
    if (token == null || token.isEmpty || userId == null) {
      return const SyncResult(success: false, message: 'Sesi tidak valid');
    }

    await _dbHelper.setCurrentUserId(userId);
    if (!await isOnline()) {
      _status = SyncStatus.offline;
      return const SyncResult(
        success: false,
        message: 'Tidak ada koneksi internet',
      );
    }

    await _dbHelper.getPengaturan(userId: userId);
    final pendingPengaturan = await _dbHelper.getUnsyncedPengaturan(
      userId: userId,
    );
    final settingsSynced = await _syncPendingPengaturan(
      token: token,
      userId: userId,
      pendingPengaturan: pendingPengaturan,
    );

    // Hapus dulu, supaya yang sudah dihapus tidak terunduh lagi.
    await _flushRiwayatDeletes(token, userId);

    final result = await _syncPendingRiwayat(
      token: token,
      userId: userId,
      settingsSynced: settingsSynced,
      hadPendingPengaturan: pendingPengaturan != null,
    );
    if (result.success) await _downloadRiwayat(token, userId);
    return result;
  }

  Map<String, String> _authHeaders(String token) => {
    'Accept': 'application/json',
    'Authorization': 'Bearer $token',
  };

  Future<void> _flushRiwayatDeletes(String token, int userId) async {
    final pending = await RiwayatDeleteQueue.read(userId);
    if (pending.isEmpty) return;
    final baseUrl = await AuthService.getBaseUrl();
    for (final entry in pending) {
      final path = entry == RiwayatDeleteQueue.all
          ? '/riwayat'
          : '/riwayat/${Uri.encodeComponent(entry)}';
      final response = await _client
          .delete(Uri.parse('$baseUrl$path'), headers: _authHeaders(token))
          .timeout(const Duration(seconds: 15));
      // Gagal: biarkan di antrean untuk siklus berikutnya.
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await RiwayatDeleteQueue.remove(userId, entry);
      }
    }
  }

  /// Mengambil riwayat teks dari server (dibuat di perangkat lain atau sebelum
  /// pasang ulang). Kegagalan di sini tidak menggagalkan unggahan.
  Future<void> _downloadRiwayat(String token, int userId) async {
    try {
      final baseUrl = await AuthService.getBaseUrl();
      final response = await _client
          .get(Uri.parse('$baseUrl/riwayat'), headers: _authHeaders(token))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['riwayat'] is! List) return;

      final skip = await RiwayatDeleteQueue.read(userId);
      if (skip.contains(RiwayatDeleteQueue.all)) return;
      // Pengguna bisa saja berganti selama menunggu jawaban.
      if ((await _authService.getSession())?.userId != userId) return;

      await _dbHelper.insertDownloadedRiwayat(
        (decoded['riwayat'] as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
        userId: userId,
        skip: skip,
      );
    } catch (e) {
      debugPrint('Unduh riwayat gagal: ${e.runtimeType}');
    }
  }

  Future<bool> _syncPendingPengaturan({
    required String token,
    required int userId,
    required Map<String, dynamic>? pendingPengaturan,
  }) async {
    if (pendingPengaturan == null) return false;
    final push = await _reconciler.pushPengaturan(token, pendingPengaturan);
    if (!push.success) return false;

    await _reconciler.reconcile(
      serverPengaturan: push.serverPengaturan,
      pendingPengaturan: pendingPengaturan,
      userId: userId,
    );
    return true;
  }

  Future<SyncResult> _syncPendingRiwayat({
    required String token,
    required int userId,
    required bool settingsSynced,
    required bool hadPendingPengaturan,
  }) async {
    final pending = await _dbHelper.getUnsyncedRiwayat(
      userId: userId,
      limit: maxRiwayatPerBatch,
    );
    final response = await _postRiwayatBatch(token, pending);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return SyncResult(
        success: false,
        settingsSynced: settingsSynced,
        message: 'Server merespons ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> ||
        decoded['status'] != 'success' ||
        decoded['synced_riwayat'] is! List) {
      return SyncResult(
        success: false,
        settingsSynced: settingsSynced,
        message: 'Respons server tidak valid',
      );
    }

    final changed = await _confirmAcknowledgedRiwayat(
      pending: pending,
      acknowledgedRaw: decoded['synced_riwayat'] as List,
      userId: userId,
    );

    if (!hadPendingPengaturan) {
      final serverPengaturan = decoded['pengaturan'] is Map<String, dynamic>
          ? decoded['pengaturan'] as Map<String, dynamic>
          : null;
      await _reconciler.reconcile(
        serverPengaturan: serverPengaturan,
        pendingPengaturan: null,
        userId: userId,
      );
    }

    return SyncResult(
      success: true,
      syncedCount: changed,
      settingsSynced: settingsSynced,
    );
  }

  /// Waktu lokal tersimpan tanpa zona; kirim sebagai UTC agar server tidak
  /// menganggapnya sudah UTC. Nilai yang tidak terbaca dikirim apa adanya.
  static Object? _toUtcIso(Object? value) {
    final parsed = value is String ? DateTime.tryParse(value) : null;
    return parsed?.toUtc().toIso8601String() ?? value;
  }

  Future<http.Response> _postRiwayatBatch(
    String token,
    List<Map<String, dynamic>> pending,
  ) async {
    final baseUrl = await AuthService.getBaseUrl();
    final payload = {
      'riwayat': pending
          .map(
            (row) => {
              'client_uuid': row['client_uuid'],
              'judul': row['judul'],
              'isi_teks': row['isi_teks'],
              'jumlah_kata': row['jumlah_kata'],
              'sumber': row['sumber'],
              'waktu': _toUtcIso(row['waktu']),
            },
          )
          .toList(),
    };
    return _client
        .post(
          Uri.parse('$baseUrl/sync'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 15));
  }

  Future<int> _confirmAcknowledgedRiwayat({
    required List<Map<String, dynamic>> pending,
    required List acknowledgedRaw,
    required int userId,
  }) {
    final acknowledged = acknowledgedRaw.whereType<String>().toSet();
    final confirmations = pending
        .where((row) => acknowledged.contains(row['client_uuid']))
        .map(
          (row) => {
            'client_uuid': row['client_uuid'],
            'updated_at': row['updated_at'],
          },
        )
        .toList();
    return _dbHelper.confirmRiwayatSynced(confirmations, userId: userId);
  }

  void _finishSyncCycle() {
    if (_status == SyncStatus.syncing) _status = SyncStatus.idle;
    if (_resyncRequested) {
      _resyncRequested = false;
      unawaited(syncPending());
    }
  }
}
