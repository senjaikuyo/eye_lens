import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';
import 'package:eye_lens/features/speech/logic/auto_play_helper.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_controller.dart';
import 'package:eye_lens/features/image_area/logic/lens_selection_helper.dart';
import 'package:eye_lens/features/ocr/reading_order/text_cluster_helper.dart';
import 'package:eye_lens/features/image_area/screen/widgets/full_image_reset_button.dart';
import 'package:eye_lens/features/image_area/screen/widgets/google_lens_frame_painter.dart';
import 'package:eye_lens/features/image_area/screen/widgets/ocr_debug_badge.dart';

/// Menentukan apakah overlay visual debug OCR (kotak hijau/merah) diaktifkan.
/// Default bernilai false: citra tampil bersih ala Google Lens tanpa kotak pada teks.
const bool kDebugOcrOverlay = false;

/// Widget untuk menampilkan citra hasil scan dengan deteksi kelompok teks otomatis
/// dan bingkai pemilih area ala Google Lens.
///
/// Fitur utama:
/// - Bingkai awal mencakup seluruh gambar; pengguna dapat memilih kelompok teks.
/// - 4 sudut putih tipis berbentuk huruf L melengkung tanpa garis penuh, tanpa glow,
///   dan area di luar bingkai digelapkan tipis lewat scrim transparan.
/// - Menempel pada citra saat di-zoom (pinch) atau digeser (pan satu jari di dalam/luar bingkai).
/// - Mengetuk kelompok teks lain memindahkan bingkai dengan animasi 200 ms (bahkan saat Full image).
/// - Menyeret salah satu dari 8 titik pegangan mengubah ukuran bingkai (resize manual),
///   dengan area sentuh 48dp yang tetap bisa disentuh saat menempel di tepi layar.
/// - State bingkai dan zoom disimpan di LensSelectionController sehingga bertahan saat
///   berpindah ke mode teks dan kembali.
/// Callback saat hasil seleksi teks dan pemicu perubahan bingkai selesai dihitung.
typedef OnSelectionComputedCallback = void Function(
  LensSelectionResult result,
  FrameChangeTrigger trigger,
);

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

  /// Posisi bingkai seleksi dalam koordinat piksel citra asli [0, width] x [0, height].
  final ValueNotifier<Rect> _imageCropRectNotifier = ValueNotifier<Rect>(
    Rect.zero,
  );

  List<TextCluster> _clusters = const [];
  Size _viewportSize = Size.zero;
  Timer? _debounceTimer;

  LensHandlePosition _activeHandle = LensHandlePosition.none;
  Offset _dragStartGlobal = Offset.zero;
  Rect _dragStartImageRect = Rect.zero;
  bool _isInteractivePanEnabled = true;
  bool _suppressTransformListener = false;
  FrameChangeTrigger _latestTrigger = FrameChangeTrigger.initialLoad;

  @override
  void initState() {
    super.initState();
    final ctrl = widget.controller;
    _transformationController = TransformationController(
      ctrl != null && ctrl.isInitialized
          ? ctrl.transformMatrix
          : Matrix4.identity(),
    );
    _transformationController.addListener(_onTransformationChanged);

    _switchAnimationController = AnimationController(
      vsync: this,
      duration: TextClusterHelper.switchAnimationDuration,
    );
    _switchAnimationController.addListener(() {
      if (_switchAnimation?.value != null) {
        _imageCropRectNotifier.value = _switchAnimation!.value!;
        widget.controller?.setCropRect(
          _switchAnimation!.value!,
          isManual: false,
        );
      }
    });
    _switchAnimationController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _scheduleSelectionCompute();
      }
    });

    _initOrRestoreClusters();
  }

  bool _canRestoreFromController(LensSelectionController? ctrl) {
    return ctrl != null && ctrl.matchesImageSize(widget.imageSize);
  }

  void _initOrRestoreClusters({bool forceResetToFull = false}) {
    List<OcrLineData> linesToUse = widget.rawLines;
    if (linesToUse.isEmpty && widget.elements.isNotEmpty) {
      linesToUse = widget.elements.map((e) {
        return OcrLineData(text: e.text, boundingBox: e.boundingBox);
      }).toList();
    }

    if (linesToUse.isEmpty ||
        widget.imageSize.width <= 0 ||
        widget.imageSize.height <= 0) {
      _clusters = const [];
      _imageCropRectNotifier.value = Rect.zero;
      return;
    }

    _clusters = TextClusterHelper.detectClusters(
      filteredLines: linesToUse,
      imageSize: widget.imageSize,
    );

    final ctrl = widget.controller;
    if (!forceResetToFull && _canRestoreFromController(ctrl)) {
      // Pulihkan state yang tersimpan bila dimensi gambar masih sama.
      _imageCropRectNotifier.value = ctrl!.imageCropRect;
    } else {
      // Mulai dari seluruh gambar (termasuk setelah rotasi preview landscape).
      final initialRect = Offset.zero & widget.imageSize;
      _imageCropRectNotifier.value = initialRect;
      if (forceResetToFull) {
        ctrl?.resetToFullImage(widget.imageSize);
      } else {
        ctrl?.markInitialized(initialRect, imageSize: widget.imageSize);
      }
    }
  }

  @override
  void didUpdateWidget(covariant OcrImageOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final imageChanged =
        widget.imageSize != oldWidget.imageSize ||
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

    if (widget.rawLines != oldWidget.rawLines ||
        widget.elements != oldWidget.elements) {
      _initOrRestoreClusters();
      _scheduleSelectionCompute();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _switchAnimationController.dispose();
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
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
      if (!mounted) return;
      _computeAndNotifySelection();
    });
  }

  void _computeAndNotifySelection() {
    final imageCropRect = _imageCropRectNotifier.value;
    if (_viewportSize.isEmpty) return;

    if (imageCropRect == Rect.zero ||
        imageCropRect.width <= 0 ||
        imageCropRect.height <= 0) {
      widget.onSelectionComputed?.call(
        LensSelectionResult.empty,
        _latestTrigger,
      );
      return;
    }

    final ctrl = widget.controller;
    if (ctrl != null &&
        !ctrl.shouldRecompute(imageCropRect) &&
        ctrl.cachedResult != null) {
      // Lewati komputasi ulang jika bingkai tidak berubah sejak teks terakhir disiapkan
      widget.onSelectionComputed?.call(ctrl.cachedResult!, _latestTrigger);
      return;
    }

    List<OcrLineData> linesToUse = widget.rawLines;
    if (linesToUse.isEmpty && widget.elements.isNotEmpty) {
      linesToUse = widget.elements.map((e) {
        return OcrLineData(text: e.text, boundingBox: e.boundingBox);
      }).toList();
    }

    final result = LensSelectionHelper.selectTextInCrop(
      rawLines: linesToUse,
      imageCropRect: imageCropRect,
      originalImageSize: widget.imageSize,
    );

    ctrl?.cacheResult(result, imageCropRect);
    widget.onSelectionComputed?.call(result, _latestTrigger);
  }

  /// Mereset zoom ke 1x dan membentangkan bingkai ke seluruh citra.
  void _resetZoomAndFitImage() {
    _latestTrigger = FrameChangeTrigger.fullImage;
    HapticFeedback.mediumImpact();
    widget.onFrameChanging?.call();

    // Kembalikan zoom ke 1x
    _transformationController.value = Matrix4.identity();
    widget.controller?.setTransformMatrix(Matrix4.identity());

    // Rentangkan bingkai ke seluruh citra asli
    final fullRect = Rect.fromLTWH(
      0.0,
      0.0,
      widget.imageSize.width,
      widget.imageSize.height,
    );
    _imageCropRectNotifier.value = fullRect;
    widget.controller?.resetToFullImage(widget.imageSize);

    _scheduleSelectionCompute();
  }

  void _handleTapAtScreenPoint(Offset screenPoint) {
    if (_viewportSize.isEmpty ||
        widget.imageSize.width <= 0 ||
        widget.imageSize.height <= 0) {
      return;
    }

    final imagePoint = LensSelectionHelper.screenToImagePoint(
      screenPoint: screenPoint,
      transformMatrix: _transformationController.value,
      viewportSize: _viewportSize,
      originalImageSize: widget.imageSize,
    );

    final decision = TextClusterHelper.evaluateTapDecision(
      imagePoint: imagePoint,
      clusters: _clusters,
      activeFrameRect: _imageCropRectNotifier.value,
    );

    if (decision.shouldAnimate && decision.targetRect != null) {
      _animateToCluster(decision.targetRect!);
    }
  }

  void _animateToCluster(Rect targetBoundingBox) {
    _latestTrigger = FrameChangeTrigger.tapCluster;
    widget.onFrameChanging?.call();
    HapticFeedback.selectionClick();

    _switchAnimationController.stop();

    final startRect = _imageCropRectNotifier.value == Rect.zero
        ? targetBoundingBox
        : _imageCropRectNotifier.value;

    _switchAnimation = RectTween(begin: startRect, end: targetBoundingBox)
        .animate(
          CurvedAnimation(
            parent: _switchAnimationController,
            curve: Curves.easeInOutCubic,
          ),
        );

    widget.controller?.animateToCluster(targetBoundingBox);
    _switchAnimationController.forward(from: 0.0);
  }

  void _handleHandlePanStart(
    LensHandlePosition handle,
    DragStartDetails details,
  ) {
    _latestTrigger = FrameChangeTrigger.dragHandle;
    _activeHandle = handle;
    _dragStartGlobal = details.globalPosition;
    _dragStartImageRect = _imageCropRectNotifier.value;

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
      transformMatrix: _transformationController.value,
      viewportSize: _viewportSize,
      originalImageSize: widget.imageSize,
      minFrameSizeDp: LensSelectionHelper.minFrameSize,
    );

    _imageCropRectNotifier.value = newRect;
    widget.controller?.setCropRect(newRect, isManual: true);
    _scheduleSelectionCompute();
  }

  void _handleHandlePanEnd(DragEndDetails details) {
    _activeHandle = LensHandlePosition.none;
    HapticFeedback.lightImpact();
    _computeAndNotifySelection();
  }

  Widget _buildHandle({
    required LensHandlePosition position,
    required Rect screenFrameRect,
    required String semanticsLabel,
  }) {
    final touchRect = LensSelectionHelper.computeHandleTouchRect(
      position: position,
      screenFrameRect: screenFrameRect,
      viewportSize: _viewportSize,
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final containerSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (_viewportSize != containerSize) {
          _viewportSize = containerSize;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final ctrl = widget.controller;
            if (_canRestoreFromController(ctrl)) {
              _imageCropRectNotifier.value = ctrl!.imageCropRect;
            } else if (widget.imageSize.width > 0 &&
                widget.imageSize.height > 0) {
              final initialRect = Offset.zero & widget.imageSize;
              _imageCropRectNotifier.value = initialRect;
              ctrl?.markInitialized(initialRect, imageSize: widget.imageSize);
            }
            _computeAndNotifySelection();
          });
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. InteractiveViewer: zoom cubit & seret di luar bingkai
            InteractiveViewer(
              transformationController: _transformationController,
              panEnabled: _isInteractivePanEnabled,
              minScale: 1.0,
              maxScale: 6.0,
              boundaryMargin: EdgeInsets.zero,
              clipBehavior: Clip.hardEdge,
              child: Center(
                child: Image.memory(
                  widget.imageBytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.high,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                ),
              ),
            ),

            // 2. Lapisan tap detector transparan untuk deteksi perpindahan kelompok teks di luar bingkai
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTapUp: (details) =>
                    _handleTapAtScreenPoint(details.localPosition),
              ),
            ),

            // 3. Bingkai pemilih area Google Lens
            AnimatedBuilder(
              animation: Listenable.merge([
                _transformationController,
                _imageCropRectNotifier,
              ]),
              builder: (context, _) {
                final imageCropRect = _imageCropRectNotifier.value;
                if (imageCropRect == Rect.zero ||
                    imageCropRect.width <= 0 ||
                    imageCropRect.height <= 0 ||
                    _viewportSize.isEmpty) {
                  return const SizedBox.shrink();
                }

                final screenFrameRect =
                    LensSelectionHelper.imageToScreenCoordinates(
                      imageRect: imageCropRect,
                      transformMatrix: _transformationController.value,
                      viewportSize: _viewportSize,
                      originalImageSize: widget.imageSize,
                    );

                if (screenFrameRect.width <= 0 || screenFrameRect.height <= 0) {
                  return const SizedBox.shrink();
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Scrim gelap tipis & 4 sudut putih tipis ala Google Lens
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: GoogleLensFramePainter(
                          frameRect: screenFrameRect,
                        ),
                      ),
                    ),

                    // Lapisan gestur seret satu jari di dalam bingkai + tap seleksi kelompok
                    Positioned(
                      left: screenFrameRect.left,
                      top: screenFrameRect.top,
                      width: screenFrameRect.width,
                      height: screenFrameRect.height,
                      child: Semantics(
                        label: strings.isIndonesian
                            ? '${strings.googleLensFrame}. Geser dengan satu jari untuk memindahkan bingkai.'
                            : '${strings.googleLensFrame}. Drag with one finger to move frame.',
                        container: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) {
                            final screenPoint = Offset(
                              screenFrameRect.left + details.localPosition.dx,
                              screenFrameRect.top + details.localPosition.dy,
                            );
                            _handleTapAtScreenPoint(screenPoint);
                          },
                          onPanStart: (details) {
                            _latestTrigger = FrameChangeTrigger.moveFrame;
                            setState(() {
                              _isInteractivePanEnabled = false;
                            });
                            _dragStartGlobal = details.globalPosition;
                            _dragStartImageRect = _imageCropRectNotifier.value;
                            HapticFeedback.selectionClick();
                            widget.onFrameChanging?.call();
                          },
                          onPanUpdate: (details) {
                            final totalDelta =
                                details.globalPosition - _dragStartGlobal;
                            final newRect = LensSelectionHelper.dragImageFrame(
                              currentImageRect: _dragStartImageRect,
                              deltaScreen: totalDelta,
                              transformMatrix: _transformationController.value,
                              viewportSize: _viewportSize,
                              originalImageSize: widget.imageSize,
                            );
                            _imageCropRectNotifier.value = newRect;
                            widget.controller?.setCropRect(
                              newRect,
                              isManual: true,
                            );
                            _scheduleSelectionCompute();
                          },
                          onPanEnd: (details) {
                            setState(() {
                              _isInteractivePanEnabled = true;
                            });
                            HapticFeedback.lightImpact();
                            _computeAndNotifySelection();
                          },
                          onPanCancel: () {
                            setState(() {
                              _isInteractivePanEnabled = true;
                            });
                          },
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),

                    // 4 titik pegangan sudut
                    _buildHandle(
                      position: LensHandlePosition.topLeft,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sudut kiri atas'
                          : 'Top left corner handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.topRight,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sudut kanan atas'
                          : 'Top right corner handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.bottomLeft,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sudut kiri bawah'
                          : 'Bottom left corner handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.bottomRight,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sudut kanan bawah'
                          : 'Bottom right corner handle',
                    ),

                    // 4 titik pegangan sisi
                    _buildHandle(
                      position: LensHandlePosition.top,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sisi atas'
                          : 'Top edge handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.bottom,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sisi bawah'
                          : 'Bottom edge handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.left,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sisi kiri'
                          : 'Left edge handle',
                    ),
                    _buildHandle(
                      position: LensHandlePosition.right,
                      screenFrameRect: screenFrameRect,
                      semanticsLabel: strings.isIndonesian
                          ? 'Pegangan sisi kanan'
                          : 'Right edge handle',
                    ),

                    FullImageResetButton(
                      imageCropRect: imageCropRect,
                      imageSize: widget.imageSize,
                      isTransformIdentity: _transformationController.value
                          .isIdentity(),
                      screenFrameRect: screenFrameRect,
                      viewportSize: _viewportSize,
                      label: strings.fullImage,
                      onReset: _resetZoomAndFitImage,
                    ),
                  ],
                );
              },
            ),

            // 4. Bilah Debug OCR
            if (kDebugOcrOverlay)
              OcrDebugBadge(
                acceptedCount: widget.elements.length,
              ),
          ],
        );
      },
    );
  }
}
