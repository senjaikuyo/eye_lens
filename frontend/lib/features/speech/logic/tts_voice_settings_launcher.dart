import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Hasil pembukaan layar unduh paket suara TTS di sistem operasi.
enum TtsSettingsLaunchResult {
  /// Berhasil membuka halaman unduh data suara TTS langsung.
  installDataOpened,

  /// Berhasil membuka halaman pengaturan Text-to-Speech sistem.
  ttsSettingsOpened,

  /// Perangkat/OS tidak mendukung pembukaan langsung (mis. iOS atau OEM tertentu).
  unsupported,
}

/// Bridge untuk membuka pengaturan unduh paket suara TTS offline pada perangkat.
class TtsVoiceSettingsLauncher {
  static const MethodChannel _channel = MethodChannel(
    'com.example.eye_lens/tts_settings',
  );

  /// Mengecek apakah perangkat sedang memiliki koneksi jaringan.
  ///
  /// Dipakai untuk memberi tahu pengguna bahwa unduh paket suara membutuhkan
  /// internet sekali saja sebelum bisa dipakai offline selamanya.
  static Future<bool> hasInternetConnection() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      // Bila pengecekan gagal (mis. lingkungan test), anggap online agar tidak menghalangi.
      return true;
    }
  }

  /// Membuka halaman unduh paket suara TTS Android (atau pengaturan TTS).
  static Future<TtsSettingsLaunchResult> openVoiceDownloadSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return TtsSettingsLaunchResult.unsupported;
    }
    try {
      final response = await _channel.invokeMethod<String>(
        'openTtsVoiceDownload',
      );
      switch (response) {
        case 'install_data':
          return TtsSettingsLaunchResult.installDataOpened;
        case 'tts_settings':
          return TtsSettingsLaunchResult.ttsSettingsOpened;
        default:
          return TtsSettingsLaunchResult.unsupported;
      }
    } catch (_) {
      return TtsSettingsLaunchResult.unsupported;
    }
  }
}
