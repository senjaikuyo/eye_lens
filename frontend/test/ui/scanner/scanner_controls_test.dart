import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/camera/zoom_preset_policy.dart';
import 'package:eye_lens/services/gallery/gallery_thumbnail_service.dart';
import 'package:eye_lens/ui/scanner/widgets/gallery_thumbnail_button.dart';
import 'package:eye_lens/ui/scanner/widgets/scan_bottom_bar.dart';
import 'package:eye_lens/ui/scanner/widgets/zoom_preset_row.dart';

void main() {
  const indoStrings = AppStrings(isIndonesian: true);
  const englishStrings = AppStrings(isIndonesian: false);

  // PNG 1x1 transparan yang valid untuk menguji Image.memory.
  final onePixelPng = Uint8List.fromList(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
    ),
  );

  group('ZoomPresetRow', () {
    test('preset adaptif terhadap rentang zoom perangkat', () {
      // Maksimal 3 tombol, selalu mulai 1x: tanpa 0,5x dan tanpa 10x.
      expect(ZoomPresetPolicy.buildPresets(minZoom: 1.0, maxZoom: 10.0), [
        1.0,
        2.0,
        5.0,
      ]);
      expect(ZoomPresetPolicy.buildPresets(minZoom: 0.5, maxZoom: 2.0), [
        1.0,
        2.0,
      ]);
      expect(ZoomPresetPolicy.buildPresets(minZoom: 0.5, maxZoom: 10.0), [
        1.0,
        2.0,
        5.0,
      ]);
      expect(ZoomPresetPolicy.buildPresets(minZoom: 0.6, maxZoom: 2.0), [
        1.0,
        2.0,
      ]);
      expect(ZoomPresetPolicy.buildPresets(minZoom: 1.0, maxZoom: 4.0), [
        1.0,
        2.0,
      ]);
      expect(ZoomPresetPolicy.buildPresets(minZoom: 1.0, maxZoom: 1.0), [1.0]);
    });

    testWidgets(
      'ukuran preset aktif membesar dan preset lain mengecil dengan animasi',
      (tester) async {
        double? selected;
        var currentZoom = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: StatefulBuilder(
                  builder: (context, setState) => ZoomPresetRow(
                    currentZoom: currentZoom,
                    minZoom: 0.5,
                    maxZoom: 2.0,
                    onZoomSelected: (zoom) => setState(() {
                      selected = zoom;
                      currentZoom = zoom;
                    }),
                    strings: indoStrings,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('0,5×'), findsNothing);
        expect(find.text('1×'), findsOneWidget);
        expect(find.text('2×'), findsOneWidget);

        double buttonDiameter(Key key) => tester
            .getSize(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .width;

        expect(
          buttonDiameter(const Key('zoom_preset_1.0')),
          ZoomPresetRow.activeButtonSize,
        );
        expect(
          buttonDiameter(const Key('zoom_preset_2.0')),
          ZoomPresetRow.inactiveButtonSize,
        );

        await tester.tap(find.byKey(const Key('zoom_preset_2.0')));
        await tester.pumpAndSettle();
        expect(selected, 2.0);
        expect(
          buttonDiameter(const Key('zoom_preset_2.0')),
          ZoomPresetRow.activeButtonSize,
        );
        expect(
          buttonDiameter(const Key('zoom_preset_1.0')),
          ZoomPresetRow.inactiveButtonSize,
        );
      },
    );

    testWidgets('tanpa preset 0.5× walau perangkat mendukung', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ZoomPresetRow(
                currentZoom: 0.5,
                minZoom: 0.5,
                maxZoom: 2.0,
                onZoomSelected: (_) {},
                strings: englishStrings,
              ),
            ),
          ),
        ),
      );

      expect(find.text('0.5×'), findsNothing);
      expect(find.text('1×'), findsOneWidget);
      expect(find.text('2×'), findsOneWidget);
    });
  });

  group('GalleryThumbnailButton', () {
    testWidgets('fallback ke ikon galeri saat thumbnail tidak tersedia', (
      tester,
    ) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryThumbnailButton(
              thumbnailBytes: null,
              isLoading: false,
              semanticsLabel: 'Buka galeri, foto terakhir',
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.photo_library_outlined), findsOneWidget);
      expect(find.text('Galeri'), findsNothing);

      await tester.tap(find.byKey(const Key('gallery_thumbnail_button')));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('menampilkan indikator loading saat thumbnail dimuat', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryThumbnailButton(
              thumbnailBytes: null,
              isLoading: true,
              semanticsLabel: 'Buka galeri, foto terakhir',
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.photo_library_outlined), findsNothing);
    });

    testWidgets('menampilkan preview gambar saat thumbnail tersedia', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryThumbnailButton(
              thumbnailBytes: onePixelPng,
              isLoading: false,
              semanticsLabel: 'Buka galeri, foto terakhir',
              onTap: () {},
            ),
          ),
        ),
      );

      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.photo_library_outlined), findsNothing);
    });
  });

  group('ScanBottomBar', () {
    testWidgets('menampilkan thumbnail galeri dan shutter bulat', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                ScanBottomBar(
                  bottomPadding: 0,
                  gallerySemanticsLabel: indoStrings.galleryLatestSemantics,
                  captureSemanticsLabel: indoStrings.shutterSemantics,
                  galleryThumbnail: onePixelPng,
                  onGalleryPressed: () {},
                  onCapturePressed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('gallery_thumbnail_button')), findsOneWidget);
      expect(find.byKey(const Key('camera_shutter_button')), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_outlined), findsNothing);
    });

    testWidgets('tombol galeri dinonaktifkan saat OCR berjalan', (
      tester,
    ) async {
      var galleryTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                ScanBottomBar(
                  bottomPadding: 0,
                  gallerySemanticsLabel: indoStrings.galleryLatestSemantics,
                  captureSemanticsLabel: indoStrings.shutterSemantics,
                  onGalleryPressed: () => galleryTapped = true,
                  onCapturePressed: () {},
                  isProcessing: true,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('gallery_thumbnail_button')));
      await tester.pump();
      expect(galleryTapped, isFalse);
    });
  });

  group('GalleryThumbnailService', () {
    test('meneruskan parameter ke loader yang diinjeksi', () async {
      int? receivedSize;
      bool? receivedRequestPermission;
      final service = GalleryThumbnailService(
        loader: ({required int size, required bool requestPermission}) async {
          receivedSize = size;
          receivedRequestPermission = requestPermission;
          return onePixelPng;
        },
      );

      final result = await service.loadLatestThumbnail(
        size: 128,
        requestPermission: true,
      );

      expect(result, same(onePixelPng));
      expect(receivedSize, 128);
      expect(receivedRequestPermission, isTrue);
    });
  });
}
