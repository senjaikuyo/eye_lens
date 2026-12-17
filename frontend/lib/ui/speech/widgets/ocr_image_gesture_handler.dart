import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/ocr/lens_selection_helper.dart';
import 'package:eye_lens/services/ocr/text_cluster_helper.dart';
import 'package:eye_lens/services/speech/auto_play_helper.dart';
import 'package:eye_lens/ui/speech/lens_selection_controller.dart';

/// Lapisan gestur untuk menggeser bingkai seleksi satu jari, mengubah ukuran
/// bingkai melalui 8 titik pegangan, serta mendeteksi ketukan perpindahan kelompok teks.
class OcrImageGestureHandler extends StatefulWidget {
  final Rect screenFrameRect;
  final Size viewportSize;
  final Size imageSize;
  final TransformationController transformationController;
  final ValueNotifier<Rect> imageCropRectNotifier;
  final LensSelectionController? controller;
  final ValueChanged<bool> onInteractivePanChanged;
  final ValueChanged<FrameChangeTrigger> onTriggerChanged;
  final VoidCallback? onFrameChanging;
  final VoidCallback onScheduleCompute;
  final VoidCallback onComputeImmediate;
  final ValueChanged<Offset> onTapScreenPoint;

  const OcrImageGestureHandler({
    super.key,
    required this.screenFrameRect,
    required this.viewportSize,
    required this.imageSize,
    required this.transformationController,
    required this.imageCropRectNotifier,
    this.controller,
    required this.onInteractivePanChanged,
    required this.onTriggerChanged,
    this.onFrameChanging,
    required this.onScheduleCompute,
    required this.onComputeImmediate,
    required this.onTapScreenPoint,
  });

  /// Mengevaluasi titik ketukan pada layar untuk menentukan target bingkai
  /// kelompok teks berikutnya jika ada.
  static Rect? resolveTapTarget({
    required Offset screenPoint,
    required Size viewportSize,
    required Size imageSize,
    required Matrix4 transformMatrix,
    required List<TextCluster> clusters,
    required Rect activeFrameRect,
  }) {
    if (viewportSize.isEmpty || imageSize.width <= 0 || imageSize.height <= 0) {
      return null;
    }

    final imagePoint = LensSelectionHelper.screenToImagePoint(
      screenPoint: screenPoint,
      transformMatrix: transformMatrix,
      viewportSize: viewportSize,
      originalImageSize: imageSize,
    );

    final decision = TextClusterHelper.evaluateTapDecision(
      imagePoint: imagePoint,
      clusters: clusters,
      activeFrameRect: activeFrameRect,
    );

    return decision.shouldAnimate ? decision.targetRect : null;
  }

  @override
  State<OcrImageGestureHandler> createState() => _OcrImageGestureHandlerState();
}

class _OcrImageGestureHandlerState extends State<OcrImageGestureHandler> {
  LensHandlePosition _activeHandle = LensHandlePosition.none;
  Offset _dragStartGlobal = Offset.zero;
  Rect _dragStartImageRect = Rect.zero;

  void _handleHandlePanStart(
    LensHandlePosition handle,
    DragStartDetails details,
  ) {
    widget.onTriggerChanged(FrameChangeTrigger.dragHandle);
    _activeHandle = handle;
    _dragStartGlobal = details.globalPosition;
    _dragStartImageRect = widget.imageCropRectNotifier.value;

    HapticFeedback.selectionClick();
    widget.onFrameChanging?.call();
  }

  void _handleHandlePanUpdate(DragUpdateDetails details) {
    if (_activeHandle == LensHandlePosition.none) return;

    final totalDelta = details.globalPosition - _dragStartGlobal;
    final newRect = LensSelectionHelper.resizeImageFrame(
      currentImageRect: _dragStartImageRect,
      handle: _activeHandle,
      deltaScreen: totalDelta,
      transformMatrix: widget.transformationController.value,
      viewportSize: widget.viewportSize,
      originalImageSize: widget.imageSize,
      minFrameSizeDp: LensSelectionHelper.minFrameSize,
    );

    widget.imageCropRectNotifier.value = newRect;
    widget.controller?.setCropRect(newRect, isManual: true);
    widget.onScheduleCompute();
  }

  void _handleHandlePanEnd(DragEndDetails details) {
    _activeHandle = LensHandlePosition.none;
    HapticFeedback.lightImpact();
    widget.onComputeImmediate();
  }

  void _handleFramePanStart(DragStartDetails details) {
    widget.onTriggerChanged(FrameChangeTrigger.moveFrame);
    widget.onInteractivePanChanged(false);
    _dragStartGlobal = details.globalPosition;
    _dragStartImageRect = widget.imageCropRectNotifier.value;
    HapticFeedback.selectionClick();
    widget.onFrameChanging?.call();
  }

  void _handleFramePanUpdate(DragUpdateDetails details) {
    final totalDelta = details.globalPosition - _dragStartGlobal;
    final newRect = LensSelectionHelper.dragImageFrame(
      currentImageRect: _dragStartImageRect,
      deltaScreen: totalDelta,
      transformMatrix: widget.transformationController.value,
      viewportSize: widget.viewportSize,
      originalImageSize: widget.imageSize,
    );
    widget.imageCropRectNotifier.value = newRect;
    widget.controller?.setCropRect(newRect, isManual: true);
    widget.onScheduleCompute();
  }

  void _handleFramePanEnd(DragEndDetails details) {
    widget.onInteractivePanChanged(true);
    HapticFeedback.lightImpact();
    widget.onComputeImmediate();
  }

  Widget _buildHandle(LensHandlePosition position, String semanticsLabel) {
    final touchRect = LensSelectionHelper.computeHandleTouchRect(
      position: position,
      screenFrameRect: widget.screenFrameRect,
      viewportSize: widget.viewportSize,
    );

    if (touchRect.width <= 0 || touchRect.height <= 0) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: touchRect.left,
      top: touchRect.top,
      width: touchRect.width,
      height: touchRect.height,
      child: Semantics(
        label: semanticsLabel,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _handleHandlePanStart(position, d),
          onPanUpdate: _handleHandlePanUpdate,
          onPanEnd: _handleHandlePanEnd,
          onPanCancel: () => _activeHandle = LensHandlePosition.none,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isId = strings.isIndonesian;
    final rect = widget.screenFrameRect;

    final handles = <(LensHandlePosition, String)>[
      (LensHandlePosition.topLeft, isId ? 'Pegangan sudut kiri atas' : 'Top left corner handle'),
      (LensHandlePosition.topRight, isId ? 'Pegangan sudut kanan atas' : 'Top right corner handle'),
      (LensHandlePosition.bottomLeft, isId ? 'Pegangan sudut kiri bawah' : 'Bottom left corner handle'),
      (LensHandlePosition.bottomRight, isId ? 'Pegangan sudut kanan bawah' : 'Bottom right corner handle'),
      (LensHandlePosition.top, isId ? 'Pegangan sisi atas' : 'Top edge handle'),
      (LensHandlePosition.bottom, isId ? 'Pegangan sisi bawah' : 'Bottom edge handle'),
      (LensHandlePosition.left, isId ? 'Pegangan sisi kiri' : 'Left edge handle'),
      (LensHandlePosition.right, isId ? 'Pegangan sisi kanan' : 'Right edge handle'),
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        // Lapisan gestur seret satu jari di dalam bingkai + tap seleksi kelompok
        Positioned(
          left: rect.left,
          top: rect.top,
          width: rect.width,
          height: rect.height,
          child: Semantics(
            label: isId
                ? '${strings.googleLensFrame}. Geser dengan satu jari untuk memindahkan bingkai.'
                : '${strings.googleLensFrame}. Drag with one finger to move frame.',
            container: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => widget.onTapScreenPoint(
                Offset(
                  rect.left + details.localPosition.dx,
                  rect.top + details.localPosition.dy,
                ),
              ),
              onPanStart: _handleFramePanStart,
              onPanUpdate: _handleFramePanUpdate,
              onPanEnd: _handleFramePanEnd,
              onPanCancel: () => widget.onInteractivePanChanged(true),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        for (final (pos, label) in handles) _buildHandle(pos, label),
      ],
    );
  }
}
