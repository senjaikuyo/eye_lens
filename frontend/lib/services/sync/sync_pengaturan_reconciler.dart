import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/services/auth/auth_service.dart';

class SettingsPushResult {
  final bool success;
  final Map<String, dynamic>? serverPengaturan;

  const SettingsPushResult({required this.success, this.serverPengaturan});
}

/// Menangani pengiriman pengaturan (`PUT /api/pengaturan`) dan rekonsiliasi
/// konflik per-field antara lokal dan server.
///
/// Dipakai oleh: [SyncService].
class SyncPengaturanReconciler {
  final DatabaseHelper dbHelper;
  final http.Client client;

  const SyncPengaturanReconciler({
    required this.dbHelper,
    required this.client,
  });

  Future<SettingsPushResult> pushPengaturan(
    String token,
    Map<String, dynamic> pending,
  ) async {
    try {
      final baseUrl = await AuthService.getBaseUrl();
      final response = await client
          .put(
            Uri.parse('$baseUrl/pengaturan'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(_settingsPayload(pending)),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const SettingsPushResult(success: false);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['status'] != 'success') {
        return const SettingsPushResult(success: false);
      }

      final server = decoded['pengaturan'];
      return SettingsPushResult(
        success: true,
        serverPengaturan: server is Map<String, dynamic> ? server : null,
      );
    } on TimeoutException {
      return const SettingsPushResult(success: false);
    } on http.ClientException {
      return const SettingsPushResult(success: false);
    } catch (_) {
      return const SettingsPushResult(success: false);
    }
  }

  /// Menerapkan aturan "terbaru menang" per-field untuk pengaturan.
  Future<void> reconcile({
    required Map<String, dynamic>? serverPengaturan,
    required Map<String, dynamic>? pendingPengaturan,
    required int userId,
  }) async {
    final snapshotTime = pendingPengaturan?['terakhir_diperbarui'] as String?;
    if (serverPengaturan == null) {
      if (snapshotTime != null) {
        await dbHelper.confirmPengaturanSynced(snapshotTime, userId: userId);
      }
      return;
    }

    final latestLocal = await dbHelper.getPengaturan(userId: userId);
    final latestTime = latestLocal['terakhir_diperbarui'] as String?;
    final unchangedSinceSend = pendingPengaturan == null
        ? ((latestLocal['is_synch'] as num?)?.toInt() ?? 0) == 1
        : snapshotTime != null && latestTime == snapshotTime;

    await dbHelper.applyServerPengaturan(
      serverPengaturan,
      userId: userId,
      markSynced: unchangedSinceSend,
      expectedLocalTimestamp: snapshotTime,
    );
  }

  Map<String, dynamic> _settingsPayload(Map<String, dynamic> row) => {
    'tema': row['tema'],
    'ukuran_teks': row['ukuran_teks'],
    'warna_kursor': row['warna_kursor'],
    'kontras': row['kontras'],
    'otomatis_putar': ((row['otomatis_putar'] as num?)?.toInt() ?? 1) != 0,
    'kecepatan_suara': (row['kecepatan_suara'] as num?)?.toDouble() ?? 1.0,
    'bahasa_suara': row['bahasa_suara'],
    'mode_pembacaan': row['mode_pembacaan'],
    'bahasa_aplikasi': row['bahasa_aplikasi'],
    'terakhir_diperbarui': row['terakhir_diperbarui'],
    'field_timestamps': DatabaseHelper.decodeFieldTimestamps(
      row['field_timestamps'],
      row['terakhir_diperbarui'] as String?,
    ),
  };
}
