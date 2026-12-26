import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/ocr/lens_selection_helper.dart';
import 'package:eye_lens/services/speech/auto_play_helper.dart';
import 'package:eye_lens/ui/speech/lens_selection_controller.dart';
import 'package:eye_lens/ui/speech/widgets/full_image_reset_button.dart';
import 'package:eye_lens/ui/speech/widgets/google_lens_frame_painter.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_debug_badge.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_image_gesture_handler.dart';
import 'package:eye_lens/ui/speech/widgets/pinch_zoom_gesture_recognizer.dart';

/// Lapisan tampilan citra OCR beserta bingkai pemilih area ala Google Lens,
/// tombol reset gambar penuh, dan lencana debug opsional.
class OcrImageWordLayer extends StatelessWidget {
  final Uint8List imageBytes;
  final Size imageSize;
  final TransformationController transformationController;
  final ValueNotifier<Rect> imageCropRectNotifier;
  final bool isInteractivePanEnabled;
  final LensSelectionController? controller;
  final bool showDebugBadge;
  final int acceptedElementCount;
  final ValueChanged<Size> onViewportMeasured;
  final ValueChanged<bool> onInteractivePanChanged;
  final ValueChanged<FrameChangeTrigger> onTriggerChanged;
  final VoidCallback? onFrameChanging;
  final VoidCallback onScheduleCompute;
  final VoidCallback onComputeImmediate;
  final ValueChanged<Offset> onTapScreenPoint;
  final VoidCallback onResetFullImage;

  const OcrImageWordLayer({
    super.key,
    required this.imageBytes,
    required this.imageSize,
    required this.transformationController,
    required this.imageCropRectNotifier,
    required this.isInteractivePanEnabled,
    this.controller,
    required this.showDebugBadge,
    required this.acceptedElementCount,
    required this.onViewportMeasured,
    required this.onInteractivePanChanged,
    required this.onTriggerChanged,
    this.onFrameChanging,
    required this.onScheduleCompute,
    required this.onComputeImmediate,
    required this.onTapScreenPoint,
    required this.onResetFullImage,
  });

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        onViewportMeasured(viewportSize);

        final previewStack = Stack(
          fit: StackFit.expand,
          children: [
            // 1. InteractiveViewer: zoom cubit & seret di luar bingkai
            InteractiveViewer(
              transformationController: transformationController,
              panEnabled: isInteractivePanEnabled,
              minScale: 1.0,
              maxScale: 6.0,
              boundaryMargin: EdgeInsets.zero,
              clipBehavior: Clip.hardEdge,
              child: Center(
                child: Image.memory(
                  imageBytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.high,
                  width: viewportSize.width,
                  height: viewportSize.height,
                ),
              ),
            ),

            // 2. Lapisan tap detector transparan untuk perpindahan kelompok teks di luar bingkai
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: (details) => onTapScreenPoint(details.localPosition),
              ),
            ),

            // 3. Bingkai pemilih area Google Lens
            AnimatedBuilder(
              animation: Listenable.merge([
                transformationController,
                imageCropRectNotifier,
              ]),
              builder: (context, _) {
                final imageCropRect = imageCropRectNotifier.value;
                if (imageCropRect == Rect.zero ||
                    imageCropRect.width <= 0 ||
                    imageCropRect.height <= 0 ||
                    viewportSize.isEmpty) {
                  return const SizedBox.shrink();
                }

                final screenFrameRect =
                    LensSelectionHelper.imageToScreenCoordinates(
                      imageRect: imageCropRect,
                      transformMatrix: transformationController.value,
                      viewportSize: viewportSize,
                      originalImageSize: imageSize,
                    );

                if (screenFrameRect.width <= 0 || screenFrameRect.height <= 0) {
                  return const SizedBox.shrink();
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: GoogleLensFramePainter(
                          frameRect: screenFrameRect,
                        ),
                      ),
                    ),
                    OcrImageGestureHandler(
                      screenFrameRect: screenFrameRect,
                      viewportSize: viewportSize,
                      imageSize: imageSize,
                      transformationController: transformationController,
                      imageCropRectNotifier: imageCropRectNotifier,
                      controller: controller,
                      onInteractivePanChanged: onInteractivePanChanged,
                      onTriggerChanged: onTriggerChanged,
                      onFrameChanging: onFrameChanging,
                      onScheduleCompute: onScheduleCompute,
                      onComputeImmediate: onComputeImmediate,
                      onTapScreenPoint: onTapScreenPoint,
                    ),
                    FullImageResetButton(
                      imageCropRect: imageCropRect,
                      imageSize: imageSize,
                      isTransformIdentity:
                          transformationController.value.isIdentity(),
                      screenFrameRect: screenFrameRect,
                      viewportSize: viewportSize,
                      label: strings.fullImage,
                      onReset: onResetFullImage,
                    ),
                  ],
                );
              },
            ),

            // 4. Bilah Debug OCR
            if (showDebugBadge)
              OcrDebugBadge(acceptedCount: acceptedElementCount),
          ],
        );

        // Cubit dua jari ditangani recognizer khusus di lapisan teratas
        // agar zoom bekerja di mana pun, termasuk saat bingkai sepenuh
        // gambar menutupi InteractiveViewer. Satu jari tidak diterima
        // recognizer ini, jadi seret bingkai/handle/tap tetap berjalan.
        return RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          gestures: <Type, GestureRecognizerFactory>{
            PinchZoomGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  PinchZoomGestureRecognizer
                >(() => PinchZoomGestureRecognizer(debugOwner: this), (
                  recognizer,
                ) {
                  recognizer
                    ..onPinchStart = (_) {
                      onTriggerChanged(FrameChangeTrigger.zoomPan);
                      onInteractivePanChanged(false);
                      onFrameChanging?.call();
                    }
                    ..onPinchUpdate = (update) {
                      transformationController.value =
                          LensSelectionHelper.applyPinchTransform(
                            currentMatrix: transformationController.value,
                            previousFocalPoint: update.previousFocalPoint,
                            focalPoint: update.focalPoint,
                            scaleRatio: update.scaleRatio,
                            viewportSize: viewportSize,
                          );
                    }
                    ..onPinchEnd = () {
                      onInteractivePanChanged(true);
                      onComputeImmediate();
                    };
                }),
          },
          child: previewStack,
        );
      },
    );
  }
}
