import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/scanner/scan_capture_controller.dart';
import 'package:eye_lens/ui/scanner/widgets/camera_viewfinder.dart';
import 'package:eye_lens/ui/scanner/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/ui/scanner/widgets/ocr_processing_overlay.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_bottom_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_top_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/zoom_pill_indicator.dart';
import 'package:eye_lens/ui/scanner/widgets/zoom_ruler.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Susunan tumpukan UI viewfinder kamera, kontrol atas/bawah, zoom, & overlay OCR
/// untuk [ScanningScreen].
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
        Positioned(
          right: 0,
          top: (size.height - 190) / 2,
          child: ZoomRuler(
            currentZoom: controller.currentZoom,
            minZoom: controller.minZoom,
            maxZoom: controller.maxZoom,
            onZoomChanged: controller.updateZoom,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: padding.bottom + 180,
          child: ZoomPillIndicator(
            currentZoom: controller.currentZoom,
            onTap: () => controller.updateZoom(1.0),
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
        ScanBottomBar(
          bottomPadding: padding.bottom,
          galleryText: strings.gallery,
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
