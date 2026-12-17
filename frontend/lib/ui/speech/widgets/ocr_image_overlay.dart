import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/lens_selection_helper.dart';
import 'package:eye_lens/services/ocr/text_cluster_helper.dart';
import 'package:eye_lens/services/speech/auto_play_helper.dart';
import 'package:eye_lens/ui/speech/lens_selection_controller.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_image_gesture_handler.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_image_word_layer.dart';

/// Menentukan apakah overlay visual debug OCR (kotak hijau/merah) diaktifkan.
const bool kDebugOcrOverlay = false;

/// Callback saat hasil seleksi teks dan pemicu perubahan bingkai selesai dihitung.
typedef OnSelectionComputedCallback = void Function(LensSelectionResult result, FrameChangeTrigger trigger);

/// Widget untuk menampilkan citra hasil scan dengan deteksi kelompok teks otomatis
/// dan bingkai pemilih area ala Google Lens.
class OcrImageOverlay extends StatefulWidget {
  final Uint8List imageBytes;
  final Size imageSize;
  final List<OcrLineData> rawLines;
  final List<OcrElement> elements;
  final VoidCallback? onFrameChanging;
  final OnSelectionComputedCallback? onSelectionComputed;
  final bool isDark;
  final bool isHighContrast;
  final LensSelectionController? controller;

  const OcrImageOverlay({
    super.key,
    required this.imageBytes,
    required this.imageSize,
    this.rawLines = const [],
    this.elements = const [],
    this.onFrameChanging,
    this.onSelectionComputed,
    this.isDark = true,
    this.isHighContrast = false,
    this.controller,
  });

  @override
  State<OcrImageOverlay> createState() => _OcrImageOverlayState();
}

class _OcrImageOverlayState extends State<OcrImageOverlay>
    with SingleTickerProviderStateMixin {
  late final TransformationController _transformationController;
  late final AnimationController _switchAnimationController;
  Animation<Rect?>? _switchAnimation;
  final ValueNotifier<Rect> _imageCropRectNotifier = ValueNotifier<Rect>(Rect.zero);
  List<TextCluster> _clusters = const [];
  Size _viewportSize = Size.zero;
  Timer? _debounceTimer;
  bool _isInteractivePanEnabled = true;
  bool _suppressTransformListener = false;
  FrameChangeTrigger _latestTrigger = FrameChangeTrigger.initialLoad;

  @override
  void initState() {
    super.initState();
    final ctrl = widget.controller;
    _transformationController = TransformationController(
      ctrl != null && ctrl.isInitialized ? ctrl.transformMatrix : Matrix4.identity(),
    )..addListener(_onTransformationChanged);
    _switchAnimationController = AnimationController(
      vsync: this,
      duration: TextClusterHelper.switchAnimationDuration,
    )
      ..addListener(() {
        final rect = _switchAnimation?.value;
        if (rect != null) {
          _imageCropRectNotifier.value = rect;
          widget.controller?.setCropRect(rect, isManual: false);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _scheduleSelectionCompute();
      });
    _initOrRestoreClusters();
  }

  List<OcrLineData> _resolveLines() => widget.rawLines.isNotEmpty
      ? widget.rawLines
      : widget.elements.map((e) => OcrLineData(text: e.text, boundingBox: e.boundingBox)).toList();

  bool _canRestore(LensSelectionController? ctrl) =>
      ctrl != null && ctrl.matchesImageSize(widget.imageSize);

  void _applyInitialOrRestoredRect({bool forceResetToFull = false}) {
    final ctrl = widget.controller;
    if (!forceResetToFull && _canRestore(ctrl)) {
      _imageCropRectNotifier.value = ctrl!.imageCropRect;
    } else if (widget.imageSize.width > 0 && widget.imageSize.height > 0) {
      final initialRect = Offset.zero & widget.imageSize;
      _imageCropRectNotifier.value = initialRect;
      if (forceResetToFull) {
        ctrl?.resetToFullImage(widget.imageSize);
      } else {
        ctrl?.markInitialized(initialRect, imageSize: widget.imageSize);
      }
    }
  }

  void _initOrRestoreClusters({bool forceResetToFull = false}) {
    final lines = _resolveLines();
    if (lines.isEmpty || widget.imageSize.width <= 0 || widget.imageSize.height <= 0) {
      _clusters = const [];
      _imageCropRectNotifier.value = Rect.zero;
      return;
    }
    _clusters = TextClusterHelper.detectClusters(filteredLines: lines, imageSize: widget.imageSize);
    _applyInitialOrRestoredRect(forceResetToFull: forceResetToFull);
  }

  @override
  void didUpdateWidget(covariant OcrImageOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final imageChanged = widget.imageSize != oldWidget.imageSize ||
        !identical(widget.imageBytes, oldWidget.imageBytes);

    if (imageChanged) {
      if (!_transformationController.value.isIdentity()) {
        _suppressTransformListener = true;
        try {
          _transformationController.value = Matrix4.identity();
        } finally {
          _suppressTransformListener = false;
        }
      }
      _latestTrigger = FrameChangeTrigger.initialLoad;
      _initOrRestoreClusters(forceResetToFull: true);
      _scheduleSelectionCompute();
      return;
    }
    if (widget.rawLines != oldWidget.rawLines || widget.elements != oldWidget.elements) {
      _initOrRestoreClusters();
      _scheduleSelectionCompute();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _switchAnimationController.dispose();
    _transformationController..removeListener(_onTransformationChanged)..dispose();
    _imageCropRectNotifier.dispose();
    super.dispose();
  }

  void _onTransformationChanged() {
    if (_suppressTransformListener) return;
    _latestTrigger = FrameChangeTrigger.zoomPan;
    widget.controller?.setTransformMatrix(_transformationController.value);
    widget.onFrameChanging?.call();
    _scheduleSelectionCompute();
  }

  void _scheduleSelectionCompute() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(TextClusterHelper.selectionDebounceDuration, () {
      if (mounted) _computeAndNotifySelection();
    });
  }

  void _computeAndNotifySelection() {
    final rect = _imageCropRectNotifier.value;
    if (_viewportSize.isEmpty) return;
    if (rect == Rect.zero || rect.width <= 0 || rect.height <= 0) {
      widget.onSelectionComputed?.call(LensSelectionResult.empty, _latestTrigger);
      return;
    }
    final ctrl = widget.controller;
    if (ctrl != null && !ctrl.shouldRecompute(rect) && ctrl.cachedResult != null) {
      widget.onSelectionComputed?.call(ctrl.cachedResult!, _latestTrigger);
      return;
    }
    final result = LensSelectionHelper.selectTextInCrop(
      rawLines: _resolveLines(), imageCropRect: rect, originalImageSize: widget.imageSize,
    );
    ctrl?.cacheResult(result, rect);
    widget.onSelectionComputed?.call(result, _latestTrigger);
  }

  void _resetZoomAndFitImage() {
    _latestTrigger = FrameChangeTrigger.fullImage;
    HapticFeedback.mediumImpact();
    widget.onFrameChanging?.call();
    _transformationController.value = Matrix4.identity();
    widget.controller?.setTransformMatrix(Matrix4.identity());
    _imageCropRectNotifier.value = Offset.zero & widget.imageSize;
    widget.controller?.resetToFullImage(widget.imageSize);
    _scheduleSelectionCompute();
  }

  void _handleTapAtScreenPoint(Offset screenPoint) {
    final targetRect = OcrImageGestureHandler.resolveTapTarget(
      screenPoint: screenPoint,
      viewportSize: _viewportSize,
      imageSize: widget.imageSize,
      transformMatrix: _transformationController.value,
      clusters: _clusters,
      activeFrameRect: _imageCropRectNotifier.value,
    );
    if (targetRect == null) return;

    _latestTrigger = FrameChangeTrigger.tapCluster;
    widget.onFrameChanging?.call();
    HapticFeedback.selectionClick();
    _switchAnimationController.stop();
    _switchAnimation = RectTween(
      begin: _imageCropRectNotifier.value == Rect.zero ? targetRect : _imageCropRectNotifier.value,
      end: targetRect,
    ).animate(CurvedAnimation(parent: _switchAnimationController, curve: Curves.easeInOutCubic));
    widget.controller?.animateToCluster(targetRect);
    _switchAnimationController.forward(from: 0.0);
  }

  void _handleViewportMeasured(Size containerSize) {
    if (_viewportSize == containerSize) return;
    _viewportSize = containerSize;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyInitialOrRestoredRect();
      _computeAndNotifySelection();
    });
  }

  @override
  Widget build(BuildContext context) {
    return OcrImageWordLayer(
      imageBytes: widget.imageBytes,
      imageSize: widget.imageSize,
      transformationController: _transformationController,
      imageCropRectNotifier: _imageCropRectNotifier,
      isInteractivePanEnabled: _isInteractivePanEnabled,
      controller: widget.controller,
      showDebugBadge: kDebugOcrOverlay,
      acceptedElementCount: widget.elements.length,
      onViewportMeasured: _handleViewportMeasured,
      onInteractivePanChanged: (enabled) => setState(() => _isInteractivePanEnabled = enabled),
      onTriggerChanged: (trigger) => _latestTrigger = trigger,
      onFrameChanging: widget.onFrameChanging,
      onScheduleCompute: _scheduleSelectionCompute,
      onComputeImmediate: _computeAndNotifySelection,
      onTapScreenPoint: _handleTapAtScreenPoint,
      onResetFullImage: _resetZoomAndFitImage,
    );
  }
}
