
import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/scanner/scan_capture_controller.dart';
import 'package:eye_lens/ui/scanner/widgets/camera_viewfinder.dart';
import 'package:eye_lens/ui/scanner/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/ui/scanner/widgets/ocr_processing_overlay.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_bottom_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_top_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/zoom_preset_row.dart';
import 'package:eye_lens/utils/context_extensions.dart';

class ScannerOverlayStack extends StatelessWidget {
  final ScanCaptureController controller;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onCapture;
  final VoidCallback onGallery;

  const ScannerOverlayStack({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    required this.onCapture,
    required this.onGallery,
  });

  @override
  Widget build(BuildContext context) {
    final size = context.screenSize;
    final padding = context.mediaQuery.padding;

    final isOnline = controller.isOcrOnlineAvailable;
    final statusColor = isOnline ? Colors.green : Colors.orange;

    return Stack(
      fit: StackFit.expand,
      children: [
        CameraViewfinder(
          cameraService: controller.cameraService,
          currentZoom: controller.currentZoom,
          onZoomChanged: controller.updateZoom,
          size: size,
          isInitializing: controller.isCameraStarting,
          errorMessage: controller.isCameraError
              ? strings.cameraInitError
              : null,
          initializingText: strings.cameraInitializing,
          retryText: strings.retry,
          onRetry: () => controller.cameraService.start(),
        ),

        ScanTopBar(
          topPadding: padding.top,
          isFlashOn: controller.isFlashOn,
          onToggleFlash: controller.toggleFlash,
          isDark: isDark,
          strings: strings,
        ),

        // Notifikasi status koneksi sementara.
        if (controller.isOcrStatusNoticeVisible)
          Positioned(
            top: padding.top + 85,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOnline
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_off_rounded,
                        color: statusColor,
                        size: 21,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isOnline ? 'ONLINE' : 'OFFLINE',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        Positioned(
          left: 16,
          right: 16,
          bottom: padding.bottom + 140,
          child: Center(
            child: ZoomPresetRow(
              currentZoom: controller.currentZoom,
              minZoom: controller.minZoom,
              maxZoom: controller.maxZoom,
              onZoomSelected: controller.updateZoom,
              strings: strings,
            ),
          ),
        ),

        NoTextAlertBanner(
          isVisible: controller.isNoTextAlertVisible,
          bottomPadding: padding.bottom,
          title: controller.alertTitle,
          message: controller.alertMessage,
          onClose: controller.dismissNoTextAlert,
          closeLabel: strings.close,
        ),

        if (controller.ocrFallbackNotice != null)
          Positioned(
            left: 24,
            right: 24,
            bottom: padding.bottom + 210,
            child: IgnorePointer(
              child: Material(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    controller.ocrFallbackNotice!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),

        ScanBottomBar(
          bottomPadding: padding.bottom,
          gallerySemanticsLabel: strings.galleryLatestSemantics,
          captureSemanticsLabel: strings.shutterSemantics,
          galleryThumbnail: controller.galleryThumbnail,
          isGalleryThumbnailLoading:
              controller.isGalleryThumbnailLoading,
          onGalleryPressed: onGallery,
          onCapturePressed: onCapture,
          isProcessing: controller.isProcessingOcr,
          isReady: controller.isCameraReady,
        ),

        if (controller.isProcessingOcr)
          OcrProcessingOverlay(strings: strings),
      ],
    );
  }
}
