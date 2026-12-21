import 'package:flutter/foundation.dart';
import 'package:photo_manager/photo_manager.dart';

typedef GalleryThumbnailLoader = Future<Uint8List?> Function({
  required int size,
  required bool requestPermission,
});

/// Mengambil thumbnail foto terbaru dari galeri perangkat.
///
/// Semua kegagalan (izin ditolak, galeri kosong, atau plugin error) menghasilkan
/// `null` agar UI dapat menampilkan fallback tombol galeri biasa.
class GalleryThumbnailService {
  static final GalleryThumbnailService instance = GalleryThumbnailService();

  final GalleryThumbnailLoader? loader;

  GalleryThumbnailService({this.loader});

  Future<Uint8List?> loadLatestThumbnail({
    int size = 256,
    bool requestPermission = true,
  }) async {
    final injectedLoader = loader;
    if (injectedLoader != null) {
      return injectedLoader(size: size, requestPermission: requestPermission);
    }

    try {
      const requestOption = PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.image,
          mediaLocation: false,
        ),
      );
      final state = requestPermission
          ? await PhotoManager.requestPermissionExtend(
              requestOption: requestOption,
            )
          : await PhotoManager.getPermissionState(requestOption: requestOption);
      if (!state.hasAccess) return null;

      final paths = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        onlyAll: true,
        filterOption: FilterOptionGroup(
          orders: const [
            OrderOption(type: OrderOptionType.createDate, asc: false),
          ],
        ),
      );
      if (paths.isEmpty) return null;

      final assets = await paths.first.getAssetListRange(start: 0, end: 1);
      if (assets.isEmpty) return null;

      return await assets.first.thumbnailDataWithSize(
        ThumbnailSize.square(size),
      );
    } catch (e) {
      debugPrint('[GalleryThumbnailService] Gagal memuat thumbnail: $e');
      return null;
    }
  }
}
