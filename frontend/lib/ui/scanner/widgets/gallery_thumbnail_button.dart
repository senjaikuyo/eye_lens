import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';

/// Tombol galeri berbentuk thumbnail foto terbaru dari galeri perangkat.
///
/// Jika thumbnail belum tersedia (izin ditolak, galeri kosong, atau masih
/// dimuat) tombol tetap dapat ditekan dan menampilkan placeholder/ikon galeri.
class GalleryThumbnailButton extends StatelessWidget {
  final Uint8List? thumbnailBytes;
  final bool isLoading;
  final String semanticsLabel;
  final VoidCallback? onTap;

  static const double thumbnailSize = 60;

  const GalleryThumbnailButton({
    super.key,
    required this.thumbnailBytes,
    required this.isLoading,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final bytes = thumbnailBytes;

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Tooltip(
        message: semanticsLabel,
        child: GestureDetector(
          key: const Key('gallery_thumbnail_button'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.6,
            child: Container(
              width: thumbnailSize,
              height: thumbnailSize,
              decoration: BoxDecoration(
                color: AppColors.darkSurface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: bytes != null
                  ? Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.low,
                    )
                  : isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white70,
                        ),
                      ),
                    )
                  : const Center(
                      child: Icon(
                        AppIcons.gallery,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
