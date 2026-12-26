
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

class OcrConnectivityService {
  final Connectivity _connectivity;

  OcrConnectivityService({
    Connectivity? connectivity,
  }) : _connectivity = connectivity ?? Connectivity();

  Future<bool> hasInternetAccess() async {
    HttpClient? client;

    try {
      final connections = await _connectivity
          .checkConnectivity()
          .timeout(const Duration(seconds: 5));

      if (connections.isEmpty ||
          connections.every(
            (connection) => connection == ConnectivityResult.none,
          )) {
        return false;
      }

      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 4);

      final endpoints = [
        Uri.https('connectivitycheck.gstatic.com', 'generate_204'),
        Uri.https('www.cloudflare.com', 'cdn-cgi/trace'),
      ];

      for (final endpoint in endpoints) {
        try {
          final request = await client.getUrl(endpoint).timeout(
                const Duration(seconds: 4),
              );

          request.followRedirects = true;

          final response = await request.close().timeout(
                const Duration(seconds: 4),
              );

          await response.drain<void>();

          if (response.statusCode == 204 ||
              response.statusCode == 200) {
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
