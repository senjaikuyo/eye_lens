import 'dart:math';

import 'package:flutter/material.dart';

/// Posisi titik pegangan (handle) untuk mengubah ukuran bingkai seleksi.
enum LensHandlePosition {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  top,
  bottom,
  left,
  right,
  none,
}

/// Metrik transformasi BoxFit.contain untuk memetakan antara ruang citra dan scene.
class _ContainMetrics {
  final double scale;
  final double offsetX;
  final double offsetY;
  final double renderedWidth;
  final double renderedHeight;

  const _ContainMetrics({
    required this.scale,
    required this.offsetX,
    required this.offsetY,
    required this.renderedWidth,
    required this.renderedHeight,
  });

  static _ContainMetrics? compute(Size viewportSize, Size originalImageSize) {
    if (viewportSize.width <= 0 ||
        viewportSize.height <= 0 ||
        originalImageSize.width <= 0 ||
        originalImageSize.height <= 0) {
      return null;
    }
    final scale = min(
      viewportSize.width / originalImageSize.width,
      viewportSize.height / originalImageSize.height,
    );
    if (scale <= 0) return null;

    final renderedWidth = originalImageSize.width * scale;
    final renderedHeight = originalImageSize.height * scale;
    return _ContainMetrics(
      scale: scale,
      offsetX: (viewportSize.width - renderedWidth) / 2.0,
      offsetY: (viewportSize.height - renderedHeight) / 2.0,
      renderedWidth: renderedWidth,
      renderedHeight: renderedHeight,
    );
  }
}

/// Kalkulasi geometri koordinat bingkai seleksi Google Lens antara layar dan citra.
///
/// Alur Seleksi Google Lens:
/// 1. Gestur pengguna pada layar diteruskan ke [LensSelectionHelper].
/// 2. [LensSelectionGeometry] *(di sini)* menghitung konversi koordinat layar <-> piksel citra, drag, resize, dan area sentuh handle.
/// 3. [LensSelectionHelper] memakai `imageCropRect` untuk memilih kata dan memformat teks via [TextFormatter].
class LensSelectionGeometry {
  const LensSelectionGeometry._();

  /// Menerapkan satu langkah cubit dua jari ke matriks zoom/pan preview.
  ///
  /// Titik scene di bawah titik tengah jari sebelumnya dipindah ke titik
  /// tengah sekarang sambil diskalakan, jadi gambar mengikuti jari dan
  /// membesar di sekitar titik cubit. Skala total dibatasi
  /// [minScale]..[maxScale] dan translasi dibatasi agar tepi gambar tidak
  /// masuk ke dalam viewport, sama seperti InteractiveViewer dengan
  /// boundaryMargin nol pada anak seukuran viewport.
  static Matrix4 applyPinchTransform({
    required Matrix4 currentMatrix,
    required Offset previousFocalPoint,
    required Offset focalPoint,
    required double scaleRatio,
    required Size viewportSize,
    double minScale = 1.0,
    double maxScale = 6.0,
  }) {
    final currentScale = currentMatrix.getMaxScaleOnAxis();
    if (currentScale <= 0 || scaleRatio <= 0 || viewportSize.isEmpty) {
      return currentMatrix;
    }
    final targetScale = (currentScale * scaleRatio).clamp(minScale, maxScale);
    final effectiveRatio = targetScale / currentScale;

    final matrix = Matrix4.identity()
      ..translateByDouble(focalPoint.dx, focalPoint.dy, 0, 1)
      ..scaleByDouble(effectiveRatio, effectiveRatio, effectiveRatio, 1)
      ..translateByDouble(-previousFocalPoint.dx, -previousFocalPoint.dy, 0, 1)
      ..multiply(currentMatrix);

    final translation = matrix.getTranslation();
    final minTx = viewportSize.width * (1 - targetScale);
    final minTy = viewportSize.height * (1 - targetScale);
    matrix.setTranslationRaw(
      translation.x.clamp(minTx, 0.0),
      translation.y.clamp(minTy, 0.0),
      0,
    );
    return matrix;
  }

  /// Menggeser posisi bingkai citra mengikuti gerakan jari di layar tanpa mengubah ukuran.
  static Rect dragImageFrame({
    required Rect currentImageRect,
    required Offset deltaScreen,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) {
    if (currentImageRect.width <= 0 || currentImageRect.height <= 0) {
      return currentImageRect;
    }
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return currentImageRect;

    final zoomScale = transformMatrix.getMaxScaleOnAxis();
    final totalScale = metrics.scale * (zoomScale > 0 ? zoomScale : 1.0);
    if (totalScale <= 0) return currentImageRect;

    final maxLeft = max(0.0, originalImageSize.width - currentImageRect.width);
    final maxTop = max(0.0, originalImageSize.height - currentImageRect.height);

    final newLeft = (currentImageRect.left + deltaScreen.dx / totalScale).clamp(
      0.0,
      maxLeft,
    );
    final newTop = (currentImageRect.top + deltaScreen.dy / totalScale).clamp(
      0.0,
      maxTop,
    );
    return Rect.fromLTWH(
      newLeft,
      newTop,
      currentImageRect.width,
      currentImageRect.height,
    );
  }

  /// Mengonversi persegi bingkai dari koordinat piksel citra asli ke koordinat layar.
  static Rect imageToScreenCoordinates({
    required Rect imageRect,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) {
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return Rect.zero;

    final screenTopLeft = MatrixUtils.transformPoint(
      transformMatrix,
      Offset(
        imageRect.left * metrics.scale + metrics.offsetX,
        imageRect.top * metrics.scale + metrics.offsetY,
      ),
    );
    final screenBottomRight = MatrixUtils.transformPoint(
      transformMatrix,
      Offset(
        imageRect.right * metrics.scale + metrics.offsetX,
        imageRect.bottom * metrics.scale + metrics.offsetY,
      ),
    );

    return Rect.fromLTRB(
      min(screenTopLeft.dx, screenBottomRight.dx),
      min(screenTopLeft.dy, screenBottomRight.dy),
      max(screenTopLeft.dx, screenBottomRight.dx),
      max(screenTopLeft.dy, screenBottomRight.dy),
    );
  }

  /// Mengonversi satu titik sentuh dari koordinat layar ke koordinat piksel citra asli.
  static Offset screenToImagePoint({
    required Offset screenPoint,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) {
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return Offset.zero;

    final inverse = Matrix4.identity();
    if (inverse.copyInverse(transformMatrix) == 0.0) return Offset.zero;

    final scenePoint = MatrixUtils.transformPoint(inverse, screenPoint);
    final imgX = (scenePoint.dx - metrics.offsetX) / metrics.scale;
    final imgY = (scenePoint.dy - metrics.offsetY) / metrics.scale;

    return Offset(
      imgX.clamp(0.0, originalImageSize.width),
      imgY.clamp(0.0, originalImageSize.height),
    );
  }

  /// Menyesuaikan ukuran bingkai dalam koordinat citra asli saat menyeret handle.
  static Rect resizeImageFrame({
    required Rect currentImageRect,
    required LensHandlePosition handle,
    required Offset deltaScreen,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
    required double minFrameSizeDp,
  }) {
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return currentImageRect;

    final transformScale = transformMatrix.getMaxScaleOnAxis();
    final totalScale =
        metrics.scale * (transformScale > 0 ? transformScale : 1.0);
    if (totalScale <= 0) return currentImageRect;

    final deltaImgX = deltaScreen.dx / totalScale;
    final deltaImgY = deltaScreen.dy / totalScale;
    final effectiveMinW = min(
      minFrameSizeDp / totalScale,
      originalImageSize.width,
    );
    final effectiveMinH = min(
      minFrameSizeDp / totalScale,
      originalImageSize.height,
    );

    double left = currentImageRect.left;
    double top = currentImageRect.top;
    double right = currentImageRect.right;
    double bottom = currentImageRect.bottom;

    switch (handle) {
      case LensHandlePosition.topLeft:
        left = min(left + deltaImgX, right - effectiveMinW);
        top = min(top + deltaImgY, bottom - effectiveMinH);
        break;
      case LensHandlePosition.topRight:
        right = max(right + deltaImgX, left + effectiveMinW);
        top = min(top + deltaImgY, bottom - effectiveMinH);
        break;
      case LensHandlePosition.bottomLeft:
        left = min(left + deltaImgX, right - effectiveMinW);
        bottom = max(bottom + deltaImgY, top + effectiveMinH);
        break;
      case LensHandlePosition.bottomRight:
        right = max(right + deltaImgX, left + effectiveMinW);
        bottom = max(bottom + deltaImgY, top + effectiveMinH);
        break;
      case LensHandlePosition.top:
        top = min(top + deltaImgY, bottom - effectiveMinH);
        break;
      case LensHandlePosition.bottom:
        bottom = max(bottom + deltaImgY, top + effectiveMinH);
        break;
      case LensHandlePosition.left:
        left = min(left + deltaImgX, right - effectiveMinW);
        break;
      case LensHandlePosition.right:
        right = max(right + deltaImgX, left + effectiveMinW);
        break;
      case LensHandlePosition.none:
        break;
    }

    left = left.clamp(0.0, originalImageSize.width - effectiveMinW);
    top = top.clamp(0.0, originalImageSize.height - effectiveMinH);
    right = right.clamp(left + effectiveMinW, originalImageSize.width);
    bottom = bottom.clamp(top + effectiveMinH, originalImageSize.height);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Menghitung target sentuh pegangan (minimal 48dp) agar tidak terpotong tepi layar.
  static Rect computeHandleTouchRect({
    required LensHandlePosition position,
    required Rect screenFrameRect,
    required Size viewportSize,
    required double touchSize,
  }) {
    if (position == LensHandlePosition.none) return Rect.zero;
    final half = touchSize / 2;

    double leftEdge() => screenFrameRect.left < half
        ? screenFrameRect.left
        : screenFrameRect.left - half;
    double rightEdge() => screenFrameRect.right > viewportSize.width - half
        ? screenFrameRect.right - touchSize
        : screenFrameRect.right - half;
    double topEdge() => screenFrameRect.top < half
        ? screenFrameRect.top
        : screenFrameRect.top - half;
    double bottomEdge() => screenFrameRect.bottom > viewportSize.height - half
        ? screenFrameRect.bottom - touchSize
        : screenFrameRect.bottom - half;

    switch (position) {
      case LensHandlePosition.topLeft:
        return Rect.fromLTWH(leftEdge(), topEdge(), touchSize, touchSize);
      case LensHandlePosition.topRight:
        return Rect.fromLTWH(rightEdge(), topEdge(), touchSize, touchSize);
      case LensHandlePosition.bottomLeft:
        return Rect.fromLTWH(leftEdge(), bottomEdge(), touchSize, touchSize);
      case LensHandlePosition.bottomRight:
        return Rect.fromLTWH(rightEdge(), bottomEdge(), touchSize, touchSize);
      case LensHandlePosition.top:
        return Rect.fromLTWH(
          screenFrameRect.left + half,
          topEdge(),
          max(0.0, screenFrameRect.width - touchSize),
          touchSize,
        );
      case LensHandlePosition.bottom:
        return Rect.fromLTWH(
          screenFrameRect.left + half,
          bottomEdge(),
          max(0.0, screenFrameRect.width - touchSize),
          touchSize,
        );
      case LensHandlePosition.left:
        return Rect.fromLTWH(
          leftEdge(),
          screenFrameRect.top + half,
          touchSize,
          max(0.0, screenFrameRect.height - touchSize),
        );
      case LensHandlePosition.right:
        return Rect.fromLTWH(
          rightEdge(),
          screenFrameRect.top + half,
          touchSize,
          max(0.0, screenFrameRect.height - touchSize),
        );
      case LensHandlePosition.none:
        return Rect.zero;
    }
  }

  /// Mengonversi persegi bingkai dari koordinat layar ke koordinat piksel citra asli.
  static Rect screenToImageCoordinates({
    required Rect screenRect,
    required Matrix4 transformMatrix,
    required Size viewportSize,
    required Size originalImageSize,
  }) {
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return Rect.zero;

    final inverse = Matrix4.identity();
    if (inverse.copyInverse(transformMatrix) == 0.0) return Rect.zero;

    final sceneTopLeft = MatrixUtils.transformPoint(inverse, screenRect.topLeft);
    final sceneBottomRight = MatrixUtils.transformPoint(
      inverse,
      screenRect.bottomRight,
    );

    final sceneLeft = min(sceneTopLeft.dx, sceneBottomRight.dx);
    final sceneTop = min(sceneTopLeft.dy, sceneBottomRight.dy);
    final sceneRight = max(sceneTopLeft.dx, sceneBottomRight.dx);
    final sceneBottom = max(sceneTopLeft.dy, sceneBottomRight.dy);

    final clampLeft = ((sceneLeft - metrics.offsetX) / metrics.scale).clamp(
      0.0,
      originalImageSize.width,
    );
    final clampTop = ((sceneTop - metrics.offsetY) / metrics.scale).clamp(
      0.0,
      originalImageSize.height,
    );
    final clampRight = ((sceneRight - metrics.offsetX) / metrics.scale).clamp(
      0.0,
      originalImageSize.width,
    );
    final clampBottom = ((sceneBottom - metrics.offsetY) / metrics.scale).clamp(
      0.0,
      originalImageSize.height,
    );

    return Rect.fromLTRB(
      min(clampLeft, clampRight),
      min(clampTop, clampBottom),
      max(clampLeft, clampRight),
      max(clampTop, clampBottom),
    );
  }

  /// Menghitung persegi tampilan citra di viewport pada skala 1x (BoxFit.contain).
  static Rect getRenderedImageRect({
    required Size viewportSize,
    required Size originalImageSize,
  }) {
    final metrics = _ContainMetrics.compute(viewportSize, originalImageSize);
    if (metrics == null) return Rect.zero;
    return Rect.fromLTWH(
      metrics.offsetX,
      metrics.offsetY,
      metrics.renderedWidth,
      metrics.renderedHeight,
    );
  }
}
