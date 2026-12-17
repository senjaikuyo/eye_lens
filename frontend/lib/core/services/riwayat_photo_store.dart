import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:eye_lens/core/utils/image_dimension_helper.dart';

typedef RiwayatPhotoCompressor = Future<Uint8List> Function(Uint8List bytes);

/// Menyimpan foto hasil pemindaian untuk ditampilkan di halaman riwayat.
///
/// File disimpan di folder dokumen aplikasi (privat, tidak muncul di galeri)
/// dan database hanya mencatat nama file relatif. Path absolut sengaja tidak
/// disimpan karena lokasi container aplikasi iOS dapat berubah setelah update.
class RiwayatPhotoStore {
  static const String folderName = 'riwayat_photos';
  static const int maxDimension = 1280;
  static const int jpegQuality = 72;

  static final RiwayatPhotoStore instance = RiwayatPhotoStore();

  final Future<Directory> Function() _documentsDirProvider;
  final RiwayatPhotoCompressor _compressor;
  Future<Directory>? _photosDirFuture;

  RiwayatPhotoStore({
    Future<Directory> Function()? documentsDirProvider,
    RiwayatPhotoCompressor? compressor,
  }) : _documentsDirProvider =
           documentsDirProvider ?? getApplicationDocumentsDirectory,
       _compressor = compressor ?? _defaultCompress;

  static Future<Uint8List> _defaultCompress(Uint8List bytes) async {
    var minWidth = maxDimension;
    var minHeight = maxDimension;

    // Hitung dimensi target agar sisi terpanjang tidak melebihi maxDimension,
    // termasuk untuk gambar panorama yang sangat lebar/pendek.
    final size = await ImageDimensionHelper.getImageSize(bytes);
    final longest = math.max(size.width, size.height);
    if (longest > 0) {
      final scale = longest > maxDimension ? maxDimension / longest : 1.0;
      minWidth = math.max(1, (size.width * scale).round());
      minHeight = math.max(1, (size.height * scale).round());
    }

    final result = await FlutterImageCompress.compressWithList(
      bytes,
      minWidth: minWidth,
      minHeight: minHeight,
      quality: jpegQuality,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    return Uint8List.fromList(result);
  }

  /// Nama file yang aman: hanya nama dasar berekstensi `.jpg` tanpa direktori.
  static String? normalizeFileName(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    // Tolak pemisah direktori dari platform mana pun, bukan hanya platform
    // yang sedang berjalan, agar nama tidak pernah keluar dari folder foto.
    if (trimmed.contains('/') || trimmed.contains('\\')) return null;
    final name = p.basename(trimmed);
    if (name.isEmpty || name == '.' || name == p.separator) return null;
    if (name != trimmed) return null;
    if (!name.toLowerCase().endsWith('.jpg')) return null;
    return name;
  }

  Future<Directory> _photosDirectory() async {
    final cached = _photosDirFuture;
    if (cached != null) return cached;

    final future = _resolvePhotosDirectory();
    _photosDirFuture = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_photosDirFuture, future)) {
        _photosDirFuture = null;
      }
      rethrow;
    }
  }

  Future<Directory> _resolvePhotosDirectory() async {
    final documents = await _documentsDirProvider();
    final dir = Directory(p.join(documents.path, folderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Mengompres lalu menyimpan foto. Mengembalikan nama file relatif, atau
  /// `null` bila gagal (riwayat tetap boleh disimpan tanpa foto).
  Future<String?> savePhoto(
    Uint8List bytes, {
    required String clientUuid,
  }) async {
    if (bytes.isEmpty) return null;
    final safeBase = clientUuid.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    if (safeBase.isEmpty) return null;
    final fileName = '$safeBase.jpg';

    try {
      final compressed = await _compressor(bytes);
      if (compressed.isEmpty) return null;
      final dir = await _photosDirectory();
      final file = File(p.join(dir.path, fileName));
      await file.writeAsBytes(compressed, flush: true);
      return fileName;
    } catch (e) {
      debugPrint('[RiwayatPhotoStore] Gagal menyimpan foto: ${e.runtimeType}');
      return null;
    }
  }

  /// Mengembalikan file foto bila namanya valid dan filenya ada.
  Future<File?> fileFor(String? storedName) async {
    final name = normalizeFileName(storedName);
    if (name == null) return null;
    try {
      final dir = await _photosDirectory();
      final file = File(p.join(dir.path, name));
      return await file.exists() ? file : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> readBytes(String? storedName) async {
    final file = await fileFor(storedName);
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> deletePhoto(String? storedName) async {
    final name = normalizeFileName(storedName);
    if (name == null) return;
    try {
      final dir = await _photosDirectory();
      final file = File(p.join(dir.path, name));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[RiwayatPhotoStore] Gagal menghapus foto: ${e.runtimeType}');
    }
  }

  Future<void> deletePhotos(Iterable<String?> storedNames) async {
    for (final name in storedNames) {
      await deletePhoto(name);
    }
  }

  /// Menghapus file foto yang tidak lagi direferensikan riwayat mana pun.
  Future<int> purgeOrphans(Set<String> referencedNames) async {
    try {
      final dir = await _photosDirectory();
      final referenced = referencedNames
          .map(normalizeFileName)
          .whereType<String>()
          .toSet();
      var deleted = 0;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (referenced.contains(name)) continue;
        try {
          await entity.delete();
          deleted++;
        } catch (_) {
          // Lewati file yang gagal dihapus; akan dicoba pada sweep berikutnya.
        }
      }
      return deleted;
    } catch (e) {
      debugPrint(
        '[RiwayatPhotoStore] Gagal membersihkan foto yatim: ${e.runtimeType}',
      );
      return 0;
    }
  }
}
