import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Menyiapkan model PP-OCRv5 yang ikut dibundel di dalam APK.
///
/// Plugin `mobile_ocr` menyimpan model di `context.filesDir/assets/mobile_ocr`
/// dan akan mengunduhnya bila cache belum lengkap. Dengan menyalin aset bawaan
/// ke lokasi yang sama sebelum plugin dipanggil, OCR dapat berjalan tanpa
/// internet sejak pemakaian pertama.
class OcrModelBootstrap {
  OcrModelBootstrap._();

  static const String _assetDirectory = 'assets/models/ppocrv5';
  static const String _manifestName = 'manifest.json';
  static const String _versionFileName = '.model_version';

  static Future<void>? _installation;
  static bool _installed = false;

  /// Memastikan model bawaan sudah ada di cache aplikasi.
  ///
  /// Hanya berjalan di Android. Pemanggilan berulang memakai proses yang sama
  /// dan tidak menyalin ulang berkas yang sudah lengkap.
  static Future<void> ensureInstalled() {
    if (!Platform.isAndroid || _installed) {
      return Future<void>.value();
    }

    final active = _installation;
    if (active != null) return active;

    final future = _install()
        .then((_) {
          _installed = true;
        })
        .whenComplete(() {
          _installation = null;
        });
    _installation = future;
    return future;
  }

  static Future<void> _install() async {
    final supportDirectory = await getApplicationSupportDirectory();
    final target = Directory(
      p.join(supportDirectory.path, 'assets', 'mobile_ocr'),
    );
    debugPrint('[OcrModelBootstrap] Menyiapkan model di ${target.path}');
    await installInto(target);
    debugPrint('[OcrModelBootstrap] Model siap');
  }

  /// Menyalin model dari [assetBundle] ke [target].
  ///
  /// Dipisahkan dari [ensureInstalled] agar bisa diuji tanpa Android.
  @visibleForTesting
  static Future<void> installInto(
    Directory target, {
    AssetBundle? assetBundle,
  }) async {
    final bundle = assetBundle ?? rootBundle;
    final manifestBytes = await bundle.load(
      p.posix.join(_assetDirectory, _manifestName),
    );
    final manifest = _parseManifest(manifestBytes);

    await target.create(recursive: true);
    final versionFile = File(p.join(target.path, _versionFileName));
    final cachedVersion = await versionFile.exists()
        ? (await versionFile.readAsString()).trim()
        : null;
    final cacheIsCurrent = cachedVersion == manifest.version;

    for (final asset in manifest.files) {
      final destination = File(p.join(target.path, asset.name));
      final cached =
          cacheIsCurrent &&
          await destination.exists() &&
          await destination.length() == asset.size;

      if (!cached) {
        await _copyAsset(bundle, asset.name, destination);
      }
    }

    await versionFile.writeAsString(manifest.version, flush: true);
  }

  static _ModelManifest _parseManifest(ByteData bytes) {
    final decoded = jsonDecode(utf8.decode(_asBytes(bytes)));
    if (decoded is! Map) {
      throw const FormatException('Manifest model OCR bukan objek JSON');
    }

    final version = decoded['version'];
    final rawFiles = decoded['files'];
    if (version is! String || version.isEmpty || rawFiles is! List) {
      throw const FormatException('Manifest model OCR tidak lengkap');
    }

    final files = <_ModelAsset>[];
    for (final rawFile in rawFiles) {
      if (rawFile is! Map) {
        throw const FormatException('Entri model OCR tidak valid');
      }
      final name = rawFile['name'];
      final size = rawFile['size'];
      final sha256 = rawFile['sha256'];
      if (name is! String ||
          name.isEmpty ||
          p.basename(name) != name ||
          size is! int ||
          size <= 0 ||
          sha256 is! String ||
          sha256.length != 64) {
        throw const FormatException('Entri model OCR tidak valid');
      }
      files.add(_ModelAsset(name: name, size: size));
    }

    if (files.isEmpty) {
      throw const FormatException('Manifest model OCR tidak berisi berkas');
    }

    return _ModelManifest(version: version, files: files);
  }

  static Future<void> _copyAsset(
    AssetBundle bundle,
    String name,
    File destination,
  ) async {
    final data = await bundle.load(p.posix.join(_assetDirectory, name));
    final temporary = File('${destination.path}.tmp');
    await temporary.writeAsBytes(_asBytes(data), flush: true);

    if (await destination.exists()) {
      await destination.delete();
    }
    await temporary.rename(destination.path);
  }

  static Uint8List _asBytes(ByteData data) {
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}

class _ModelManifest {
  const _ModelManifest({required this.version, required this.files});

  final String version;
  final List<_ModelAsset> files;
}

class _ModelAsset {
  const _ModelAsset({required this.name, required this.size});

  final String name;
  final int size;
}
