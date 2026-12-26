import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/speech/lens_selection_controller.dart';
import 'package:eye_lens/ui/speech/widgets/ocr_image_overlay.dart';

void main() {
  const imageSize = Size(1000, 1000);
  final imageBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
  );

  Future<LensSelectionController> pumpOverlay(
    WidgetTester tester, {
    Rect? initialCrop,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final language = LanguageProvider();
    final controller = LensSelectionController();
    if (initialCrop != null) controller.setCropRect(initialCrop);
    addTearDown(controller.dispose);
    addTearDown(language.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: language,
        child: MaterialApp(
          home: Scaffold(
            body: OcrImageOverlay(
              imageBytes: imageBytes,
              imageSize: imageSize,
              controller: controller,
              rawLines: const [
                OcrLineData(
                  text: 'Kelompok teks pertama',
                  boundingBox: Rect.fromLTWH(100, 100, 300, 30),
                ),
                OcrLineData(
                  text: 'Kelompok teks kedua',
                  boundingBox: Rect.fromLTWH(600, 700, 300, 30),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> pinch(
    WidgetTester tester,
    Offset firstStart,
    Offset secondStart,
    Offset firstEnd,
    Offset secondEnd,
  ) async {
    final first = await tester.startGesture(firstStart);
    final second = await tester.startGesture(secondStart);
    for (var step = 1; step <= 5; step++) {
      await first.moveTo(Offset.lerp(firstStart, firstEnd, step / 5)!);
      await second.moveTo(Offset.lerp(secondStart, secondEnd, step / 5)!);
      await tester.pump();
    }
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  }

  Future<void> drag(
    WidgetTester tester,
    Offset start,
    Offset totalDelta,
  ) async {
    final gesture = await tester.startGesture(start);
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(totalDelta / 6);
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('pinch zooms while the selection frame covers the whole image', (
    tester,
  ) async {
    final controller = await pumpOverlay(tester);
    expect(controller.imageCropRect, Offset.zero & imageSize);
    expect(controller.transformMatrix.getMaxScaleOnAxis(), 1);

    final first = await tester.startGesture(const Offset(350, 300));
    final second = await tester.startGesture(const Offset(450, 300));
    for (var step = 1; step <= 5; step++) {
      await first.moveTo(Offset(350 - step * 20, 300));
      await second.moveTo(Offset(450 + step * 20, 300));
      await tester.pump();
    }
    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(controller.transformMatrix.getMaxScaleOnAxis(), greaterThan(1.5));
    expect(controller.imageCropRect, Offset.zero & imageSize);
  });

  testWidgets('one finger still drags a smaller selection frame', (
    tester,
  ) async {
    const initialCrop = Rect.fromLTWH(100, 100, 300, 300);
    final controller = await pumpOverlay(tester, initialCrop: initialCrop);
    expect(controller.imageCropRect, initialCrop);

    // Viewport 800x600, gambar 1000x1000: skala contain 0.6, offset x 100.
    // Bingkai layar mulai di (160,60), pusatnya (250,150).
    final gesture = await tester.startGesture(const Offset(250, 150));
    for (var step = 0; step < 6; step++) {
      await gesture.moveBy(const Offset(10, 5));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // Delta dihitung sejak pan diterima sesudah touch slop, jadi cukup
    // buktikan bingkai benar-benar berpindah searah seretan.
    expect(controller.imageCropRect.left, greaterThan(125));
    expect(controller.imageCropRect.top, greaterThan(110));
    expect(controller.imageCropRect.size, initialCrop.size);
    expect(controller.transformMatrix.getMaxScaleOnAxis(), 1);
  });

  testWidgets('pinch across the frame edge zooms without moving selection', (
    tester,
  ) async {
    const initialCrop = Rect.fromLTWH(100, 100, 300, 300);
    final controller = await pumpOverlay(tester, initialCrop: initialCrop);

    // Jari pertama di dalam bingkai, jari kedua di luar bingkai.
    await pinch(
      tester,
      const Offset(250, 150),
      const Offset(550, 450),
      const Offset(200, 100),
      const Offset(600, 500),
    );

    expect(controller.transformMatrix.getMaxScaleOnAxis(), greaterThan(1.2));
    expect(controller.imageCropRect, initialCrop);
  });

  testWidgets('pinch scale is clamped between 1x and 6x', (tester) async {
    final controller = await pumpOverlay(tester);

    await pinch(
      tester,
      const Offset(390, 300),
      const Offset(410, 300),
      const Offset(100, 300),
      const Offset(700, 300),
    );
    expect(controller.transformMatrix.getMaxScaleOnAxis(), closeTo(6, 0.01));

    await pinch(
      tester,
      const Offset(100, 300),
      const Offset(700, 300),
      const Offset(390, 300),
      const Offset(410, 300),
    );
    expect(controller.transformMatrix.getMaxScaleOnAxis(), closeTo(1, 0.01));
    expect(controller.transformMatrix.getTranslation().x, closeTo(0, 0.01));
    expect(controller.transformMatrix.getTranslation().y, closeTo(0, 0.01));
  });

  testWidgets('handle drag still resizes the frame', (tester) async {
    const initialCrop = Rect.fromLTWH(100, 100, 300, 300);
    final controller = await pumpOverlay(tester, initialCrop: initialCrop);

    // Handle kanan bawah berada di titik layar (340,240).
    await drag(tester, const Offset(340, 240), const Offset(60, 30));

    expect(controller.imageCropRect.left, initialCrop.left);
    expect(controller.imageCropRect.top, initialCrop.top);
    expect(controller.imageCropRect.width, greaterThan(initialCrop.width));
    expect(controller.imageCropRect.height, greaterThan(initialCrop.height));
    expect(controller.transformMatrix.getMaxScaleOnAxis(), 1);
  });

  testWidgets('tap on another text cluster still moves the frame', (
    tester,
  ) async {
    final controller = await pumpOverlay(tester);
    expect(controller.imageCropRect, Offset.zero & imageSize);

    // Pusat kelompok kedua (750,715) di citra = (550,429) di layar.
    await tester.tapAt(const Offset(550, 429));
    await tester.pumpAndSettle();

    expect(controller.imageCropRect, isNot(Offset.zero & imageSize));
    expect(controller.imageCropRect.contains(const Offset(750, 715)), isTrue);
  });

  testWidgets('zoomed image pan and frame drag keep the selection intact', (
    tester,
  ) async {
    const initialCrop = Rect.fromLTWH(400, 400, 200, 200);
    final controller = await pumpOverlay(tester, initialCrop: initialCrop);

    await pinch(
      tester,
      const Offset(350, 300),
      const Offset(450, 300),
      const Offset(250, 300),
      const Offset(550, 300),
    );
    final zoomedScale = controller.transformMatrix.getMaxScaleOnAxis();
    expect(zoomedScale, greaterThan(2));
    expect(controller.imageCropRect, initialCrop);

    // Satu jari di luar bingkai menggeser gambar, seleksi tidak berubah.
    final translationBefore = controller.transformMatrix.getTranslation();
    await drag(tester, const Offset(650, 550), const Offset(-60, -30));
    final translationAfter = controller.transformMatrix.getTranslation();
    expect(translationAfter.x, lessThan(translationBefore.x));
    expect(translationAfter.y, lessThan(translationBefore.y));
    expect(controller.transformMatrix.getMaxScaleOnAxis(), zoomedScale);
    expect(controller.imageCropRect, initialCrop);

    // Satu jari di dalam bingkai menggeser bingkai, zoom tidak berubah.
    await drag(tester, const Offset(340, 270), const Offset(60, 30));
    expect(controller.imageCropRect.left, greaterThan(initialCrop.left));
    expect(controller.imageCropRect.top, greaterThan(initialCrop.top));
    expect(controller.imageCropRect.size, initialCrop.size);
    expect(controller.transformMatrix.getMaxScaleOnAxis(), zoomedScale);
  });
}
