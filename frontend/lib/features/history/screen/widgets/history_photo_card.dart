import 'dart:io';

import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/models/history_model.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';

/// Kartu riwayat bergaya grid ala Google Lens: foto besar di atas, judul dan
/// metadata di bawah. Entri lama/tanpa foto memakai ikon sumber sebagai
/// placeholder agar tetap dikenali.
class HistoryPhotoCard extends StatefulWidget {
  final HistoryModel item;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onTap;
  final Future<bool> Function() onDelete;

  /// Opsional untuk pengujian; default memakai [RiwayatPhotoStore.instance].
  final RiwayatPhotoStore? store;

  const HistoryPhotoCard({
    super.key,
    required this.item,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onTap,
    required this.onDelete,
    this.store,
  });

  /// Tinggi sel grid agar teks besar (hingga 2.5x) tidak overflow.
  ///
  /// Semua teks metadata dibatasi satu baris (dengan ellipsis bila sempit),
  /// sehingga tinggi maksimumnya pasti: tanggal 1 baris + Wrap meta 2 baris.
  static double gridExtent({
    required double cellWidth,
    required TextScaler textScaler,
  }) {
    final titleLine = textScaler.scale(17) * 1.25;
    final metaLine = textScaler.scale(14) * 1.4;
    // Foto persegi + padding 22 + judul 2 baris + gap 6 + tanggal 1 baris +
    // gap 2 + meta Wrap maks 2 baris + runSpacing 2 + cadangan 6.
    return cellWidth +
        22 +
        (titleLine * 2) +
        6 +
        metaLine +
        2 +
        (metaLine * 2) +
        2 +
        6;
  }

  @override
  State<HistoryPhotoCard> createState() => _HistoryPhotoCardState();
}

class _HistoryPhotoCardState extends State<HistoryPhotoCard> {
  Future<File?>? _photoFuture;

  RiwayatPhotoStore get _store => widget.store ?? RiwayatPhotoStore.instance;

  bool get _isSynced => widget.item.statusSinkron == 1;

  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }

  @override
  void didUpdateWidget(covariant HistoryPhotoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.fotoPath != widget.item.fotoPath ||
        oldWidget.store != widget.store) {
      _loadPhoto();
    }
  }

  void _loadPhoto() {
    final path = widget.item.fotoPath;
    _photoFuture = (path == null || path.isEmpty) ? null : _store.fileFor(path);
  }

  IconData get _sourceIcon {
    final source = widget.item.sumber.toLowerCase();
    if (source.contains('galeri') || source.contains('gallery')) {
      return Icons.photo_library_outlined;
    }
    if (source.contains('kamera') || source.contains('camera')) {
      return Icons.photo_camera_outlined;
    }
    return Icons.description_outlined;
  }

  String get _sourceLabel {
    final source = widget.item.sumber.toLowerCase();
    if (source.contains('galeri') || source.contains('gallery')) {
      return widget.strings.filterSourceGallery;
    }
    if (source.contains('kamera') || source.contains('camera')) {
      return widget.strings.filterSourceCamera;
    }
    return widget.item.sumber;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final strings = widget.strings;
    final isDark = widget.isDark;
    final isHighContrast = widget.isHighContrast;

    final titleColor = isDark ? Colors.white : AppColors.black;
    final mutedColor = isHighContrast
        ? (isDark ? const Color(0xFFE0E0E0) : const Color(0xFF333333))
        : (isDark ? const Color(0xFF999999) : const Color(0xFF718096));
    final cardBackground = isDark ? const Color(0xFF141414) : Colors.white;
    final borderSide = isHighContrast
        ? BorderSide(color: titleColor, width: 1.5)
        : BorderSide(
            color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE5E7EB),
          );
    final statusColor = _isSynced
        ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
        : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309));
    final metaStyle = TextStyle(
      color: mutedColor,
      fontSize: 14,
      fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w500,
      height: 1.4,
    );

    return Material(
      color: cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: borderSide,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildPhoto(context),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Semantics(
                      label: _sourceLabel,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isHighContrast
                              ? (isDark ? Colors.black : Colors.white)
                              : Colors.black.withValues(alpha: 0.68),
                          shape: BoxShape.circle,
                          border: isHighContrast
                              ? Border.all(
                                  color: isDark ? Colors.white : Colors.black,
                                  width: 1.5,
                                )
                              : null,
                        ),
                        child: Icon(
                          _sourceIcon,
                          size: 18,
                          color: isHighContrast
                              ? (isDark ? Colors.white : Colors.black)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: strings.delete,
                        onPressed: () {
                          widget.onDelete();
                        },
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.alertErrorBg,
                          shape: const CircleBorder(),
                        ),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 17,
                        fontWeight: isHighContrast
                            ? FontWeight.w800
                            : FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.formattedDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: metaStyle,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        Text(
                          strings.wordCount(item.jumlahKata),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: metaStyle,
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isSynced
                                  ? Icons.cloud_done_rounded
                                  : Icons.cloud_upload_rounded,
                              size: 16,
                              color: statusColor,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _isSynced ? strings.synced : strings.notSynced,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: metaStyle.copyWith(color: statusColor),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoto(BuildContext context) {
    final future = _photoFuture;
    if (future == null) return _buildPlaceholder();

    return FutureBuilder<File?>(
      future: future,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return _buildPlaceholder();
        final cacheWidth = (MediaQuery.devicePixelRatioOf(context) * 240)
            .round();
        return Semantics(
          image: true,
          label: widget.strings.historyPhotoLabel,
          child: Image.file(
            file,
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            errorBuilder: (context, error, stackTrace) => _buildPlaceholder(),
          ),
        );
      },
    );
  }

  Widget _buildPlaceholder() {
    final badgeBackground = widget.isDark
        ? const Color(0xFF1E1E1E)
        : const Color(0xFFF2F4F7);
    final iconColor = widget.isHighContrast
        ? (widget.isDark ? Colors.white : AppColors.black)
        : (widget.isDark ? const Color(0xFFB0B0C3) : const Color(0xFF4A5568));
    return Container(
      color: badgeBackground,
      alignment: Alignment.center,
      child: Icon(_sourceIcon, size: 44, color: iconColor),
    );
  }
}
