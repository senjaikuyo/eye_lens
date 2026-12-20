import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:eye_lens/ui/scanner/widgets/gallery_thumbnail_button.dart';

class ScanBottomBar extends StatelessWidget {
  final double bottomPadding;
  final String gallerySemanticsLabel;
  final String captureSemanticsLabel;
  final Uint8List? galleryThumbnail;
  final bool isGalleryThumbnailLoading;
  final VoidCallback onGalleryPressed;
  final VoidCallback onCapturePressed;
  final bool isProcessing;
  final bool isReady;

  const ScanBottomBar({
    super.key,
    required this.bottomPadding,
    required this.onGalleryPressed,
    required this.onCapturePressed,
    this.gallerySemanticsLabel = 'Buka galeri, foto terakhir',
    this.captureSemanticsLabel = 'Ambil foto untuk pindai teks',
    this.galleryThumbnail,
    this.isGalleryThumbnailLoading = false,
    this.isProcessing = false,
    this.isReady = true,
  });

  @override
  Widget build(BuildContext context) {
    final bool canInteract = isReady && !isProcessing;

    return Positioned(
      left: 0,
      right: 0,
      bottom: bottomPadding + 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Thumbnail foto terakhir dari galeri (kiri)
          Positioned(
            left: 28,
            child: GalleryThumbnailButton(
              thumbnailBytes: galleryThumbnail,
              isLoading: isGalleryThumbnailLoading,
              semanticsLabel: gallerySemanticsLabel,
              onTap: isProcessing ? null : onGalleryPressed,
            ),
          ),

          // Tombol rana bulat gaya kamera iPhone (tengah)
          Semantics(
            button: true,
            enabled: canInteract,
            label: captureSemanticsLabel,
            excludeSemantics: true,
            child: GestureDetector(
              key: const Key('camera_shutter_button'),
              behavior: HitTestBehavior.opaque,
              onTap: canInteract ? onCapturePressed : null,
              child: Opacity(
                opacity: canInteract ? 1.0 : 0.5,
                child: Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
