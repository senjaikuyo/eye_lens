import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

class OcrConnectivityService {
  final Connectivity _connectivity;

  OcrConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  /// Keputusan saat jepret. Bila pemeriksaan berkala terakhir sudah online,
  /// cukup pastikan jaringan masih menyala supaya scan tidak menunggu ping;
  /// OCR online yang gagal tetap jatuh ke offline.
  Future<bool> canReadOnline({required bool lastKnownOnline}) =>
      lastKnownOnline ? hasNetworkConnection() : hasInternetAccess();

  /// Cek seketika tanpa lalu lintas jaringan: Wi-Fi atau data menyala.
  Future<bool> hasNetworkConnection() async {
    try {
      final connections = await _connectivity.checkConnectivity().timeout(
        const Duration(seconds: 5),
      );
      return connections.any(
        (connection) => connection != ConnectivityResult.none,
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasInternetAccess() async {
    HttpClient? client;

    try {
      if (!await hasNetworkConnection()) return false;

      client = HttpClient()..connectionTimeout = const Duration(seconds: 4);

      final endpoints = [
        Uri.https('connectivitycheck.gstatic.com', 'generate_204'),
        Uri.https('www.cloudflare.com', 'cdn-cgi/trace'),
      ];

      for (final endpoint in endpoints) {
        try {
          final request = await client
              .getUrl(endpoint)
              .timeout(const Duration(seconds: 4));

          request.followRedirects = true;

          final response = await request.close().timeout(
            const Duration(seconds: 4),
          );

          await response.drain<void>();

          if (response.statusCode == 204 || response.statusCode == 200) {
            return true;
          }
        } catch (_) {
          continue;
        }
      }

      return false;
    } catch (_) {
      return false;
    } finally {
      client?.close(force: true);
    }
  }
}
