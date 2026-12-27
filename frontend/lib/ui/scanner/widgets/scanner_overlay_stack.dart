import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/scanner/scan_capture_controller.dart';
import 'package:eye_lens/ui/scanner/widgets/camera_viewfinder.dart';
import 'package:eye_lens/ui/scanner/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/ui/scanner/widgets/ocr_processing_overlay.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_bottom_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_top_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/zoom_preset_row.dart';
import 'package:eye_lens/ui/shared/ocr_engine_badge.dart';
import 'package:eye_lens/utils/context_extensions.dart';

class ScannerOverlayStack extends StatelessWidget {
  final ScanCaptureController controller;
  final AppStrings strings;
  final bool isDark;
  final VoidCallback onCapture;
  final VoidCallback onGallery;
  final GlobalKey? topBarKey;
  final GlobalKey? zoomKey;
  final GlobalKey? bottomBarKey;

  const ScannerOverlayStack({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    required this.onCapture,
    required this.onGallery,
    this.topBarKey,
    this.zoomKey,
    this.bottomBarKey,
  });

  @override
  Widget build(BuildContext context) {
    final size = context.screenSize;
    final padding = context.mediaQuery.padding;

    final isOnline = controller.isOcrOnlineAvailable;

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
          key: topBarKey,
          topPadding: padding.top,
          isFlashOn: controller.isFlashOn,
          onToggleFlash: controller.toggleFlash,
          isDark: isDark,
          strings: strings,
        ),

        // Badge status koneksi sementara: chip lembut yang sama
        // dengan badge layar hasil baca.
        if (controller.isOcrStatusNoticeVisible)
          Positioned(
            top: padding.top + 85,
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: OcrEngineBadge(isOnline: isOnline, isDark: isDark),
              ),
            ),
          ),

        Positioned(
          left: 16,
          right: 16,
          bottom: padding.bottom + 140,
          child: Center(
            child: ZoomPresetRow(
              key: zoomKey,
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
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            ),
          ),

        ScanBottomBar(
          key: bottomBarKey,
          bottomPadding: padding.bottom,
          gallerySemanticsLabel: strings.galleryLatestSemantics,
          captureSemanticsLabel: strings.shutterSemantics,
          galleryThumbnail: controller.galleryThumbnail,
          isGalleryThumbnailLoading: controller.isGalleryThumbnailLoading,
          onGalleryPressed: onGallery,
          onCapturePressed: onCapture,
          isProcessing: controller.isProcessingOcr,
          isReady: controller.isCameraReady,
        ),

        if (controller.isProcessingOcr) OcrProcessingOverlay(strings: strings),
      ],
    );
  }
}
