import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_card_meta.dart';

/// Kartu foto riwayat ala Google Lens: thumbnail persegi sudut membulat di atas,
/// baris timestamp + tombol opsi titik tiga di bawah.
class HistoryPhotoCard extends StatefulWidget {
  final HistoryModel item;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onTap;
  final Future<bool> Function() onDelete;

  /// Opsional untuk pengujian; default memakai [RiwayatPhotoStore.instance].
  final RiwayatPhotoStore? store;

  /// Opsional untuk pengujian pemformatan waktu relatif.
  final DateTime? now;

  const HistoryPhotoCard({
    super.key,
    required this.item,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onTap,
    required this.onDelete,
    this.store,
    this.now,
  });

  /// Tinggi sel grid agar footer 1 baris tetap aman pada skala teks hingga 2.5x.
  static double gridExtent({
    required double cellWidth,
    required TextScaler textScaler,
  }) {
    final footerHeight = math.max(36.0, textScaler.scale(13.5) * 1.3 + 12);
    return cellWidth + 6 + footerHeight;
  }

  @override
  State<HistoryPhotoCard> createState() => _HistoryPhotoCardState();
}

class _HistoryPhotoCardState extends State<HistoryPhotoCard> {
  Future<File?>? _photoFuture;

  RiwayatPhotoStore get _store => widget.store ?? RiwayatPhotoStore.instance;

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

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isHighContrast = widget.isHighContrast;
    final borderColor = isHighContrast
        ? (isDark ? AppColors.white : AppColors.black)
        : (isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE5E7EB));
    final placeholderBg = isDark ? const Color(0xFF141414) : AppColors.greyLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Material(
            color: placeholderBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: borderColor,
                width: isHighContrast ? 1.5 : 1.0,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: _buildPhoto(context),
            ),
          ),
        ),
        const SizedBox(height: 6),
        HistoryPhotoCardMeta(
          item: widget.item,
          strings: widget.strings,
          isDark: isDark,
          isHighContrast: isHighContrast,
          onOpen: widget.onTap,
          onDelete: widget.onDelete,
          now: widget.now,
        ),
      ],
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
        ? const Color(0xFF141414)
        : AppColors.greyLight;
    final iconColor = widget.isHighContrast
        ? (widget.isDark ? AppColors.white : AppColors.black)
        : (widget.isDark ? const Color(0xFFB0B0C3) : const Color(0xFF4A5568));
    return Container(
      color: badgeBackground,
      alignment: Alignment.center,
      child: Icon(_sourceIcon, size: 44, color: iconColor),
    );
  }
}
