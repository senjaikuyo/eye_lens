import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/models/history_model.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';
import 'package:eye_lens/features/history/screen/widgets/history_empty_state.dart';
import 'package:eye_lens/features/history/screen/widgets/history_header.dart';
import 'package:eye_lens/features/history/screen/widgets/history_photo_card.dart';

/// Store uji yang mengembalikan file tanpa IO asinkron agar FutureBuilder
/// dapat diselesaikan hanya dengan pump di widget test.
class _FakePhotoStore extends RiwayatPhotoStore {
  _FakePhotoStore(this.file);

  final File file;

  @override
  Future<File?> fileFor(String? storedName) async => file;
}

void main() {
  const strings = AppStrings(isIndonesian: true);

  // PNG 1x1 transparan yang valid.
  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  HistoryModel buildItem({
    int status = 0,
    String source = 'kamera',
    String? fotoPath,
  }) {
    return HistoryModel(
      idRiwayat: 1,
      judul: 'Catatan Belanja',
      isiTeks: 'Susu, telur, dan sayur',
      jumlahKata: 125,
      sumber: source,
      waktu: '2026-12-14T09:30:00',
      statusSinkron: status,
      fotoPath: fotoPath,
    );
  }

  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  }

  Future<void> pumpCard(WidgetTester tester, HistoryPhotoCard card) {
    const width = 220.0;
    final height = HistoryPhotoCard.gridExtent(
      cellWidth: width,
      textScaler: TextScaler.noScaling,
    );
    return pump(
      tester,
      SingleChildScrollView(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, height: height, child: card),
        ),
      ),
    );
  }

  testWidgets('HistoryPhotoCard menampilkan metadata dan fallback ikon', (
    tester,
  ) async {
    await pumpCard(
      tester,
      HistoryPhotoCard(
        item: buildItem(),
        strings: strings,
        isDark: false,
        isHighContrast: false,
        onTap: () {},
        onDelete: () async => true,
      ),
    );

    expect(find.text('Catatan Belanja'), findsOneWidget);
    expect(find.text('14/12/2026'), findsOneWidget);
    expect(find.text('125 kata'), findsOneWidget);
    expect(find.text('Belum tersinkron'), findsOneWidget);
    // Badge sumber + placeholder foto sama-sama memakai ikon kamera.
    expect(find.byIcon(Icons.photo_camera_outlined), findsNWidgets(2));
    expect(find.byType(Image), findsNothing);
  });

  testWidgets(
    'HistoryPhotoCard menampilkan sumber galeri dan status tersinkron',
    (tester) async {
      await pumpCard(
        tester,
        HistoryPhotoCard(
          item: buildItem(status: 1, source: 'galeri'),
          strings: strings,
          isDark: true,
          isHighContrast: false,
          onTap: () {},
          onDelete: () async => true,
        ),
      );

      expect(find.text('Tersinkron'), findsOneWidget);
      expect(find.byIcon(Icons.photo_library_outlined), findsNWidgets(2));
    },
  );

  testWidgets('HistoryPhotoCard menampilkan thumbnail foto bila tersedia', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('eyelens_card_test');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final photoFile = File('${tempDir.path}/foto-uji.jpg')
      ..writeAsBytesSync(tinyPng);
    final store = _FakePhotoStore(photoFile);

    const width = 220.0;
    final height = HistoryPhotoCard.gridExtent(
      cellWidth: width,
      textScaler: TextScaler.noScaling,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                height: height,
                child: HistoryPhotoCard(
                  item: buildItem(fotoPath: 'foto-uji.jpg'),
                  strings: strings,
                  isDark: false,
                  isHighContrast: false,
                  onTap: () {},
                  onDelete: () async => true,
                  store: store,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Hanya badge sumber yang memakai ikon; placeholder tidak muncul.
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    // Image.file dengan cacheWidth membungkus FileImage dalam ResizeImage.
    expect(image.image, isA<ResizeImage>());
    final resize = image.image as ResizeImage;
    expect(resize.imageProvider, isA<FileImage>());
    expect((resize.imageProvider as FileImage).file.path, photoFile.path);
  });

  testWidgets('HistoryPhotoCard meneruskan aksi buka dan hapus', (
    tester,
  ) async {
    var opened = 0;
    var deleted = 0;

    await pumpCard(
      tester,
      HistoryPhotoCard(
        item: buildItem(),
        strings: strings,
        isDark: false,
        isHighContrast: false,
        onTap: () => opened++,
        onDelete: () async {
          deleted++;
          return false;
        },
      ),
    );

    await tester.tap(find.text('Catatan Belanja'));
    expect(opened, 1);

    await tester.tap(find.byTooltip('Hapus'));
    expect(deleted, 1);
  });

  testWidgets('HistoryHeader menampilkan aksi sesuai state', (tester) async {
    var syncTapped = 0;
    var clearTapped = 0;
    var backTapped = 0;

    Widget header({bool isSyncing = false, bool hasItems = true}) {
      return HistoryHeader(
        strings: strings,
        isDark: false,
        isHighContrast: false,
        isSyncing: isSyncing,
        hasItems: hasItems,
        onBack: () => backTapped++,
        onSync: () => syncTapped++,
        onClearAll: () => clearTapped++,
      );
    }

    await pump(tester, header());

    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.byTooltip('Sinkronkan sekarang'), findsOneWidget);
    expect(find.byTooltip('Hapus Semua'), findsOneWidget);

    await tester.tap(find.byTooltip('Sinkronkan sekarang'));
    await tester.tap(find.byTooltip('Hapus Semua'));
    expect(syncTapped, 1);
    expect(clearTapped, 1);

    await pump(tester, header(isSyncing: true, hasItems: false));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('Sinkronkan sekarang'), findsNothing);
    expect(find.byTooltip('Hapus Semua'), findsNothing);
  });

  testWidgets('HistoryEmptyState menampilkan petunjuk pull-to-refresh', (
    tester,
  ) async {
    await pump(
      tester,
      const HistoryEmptyState(strings: strings, isDark: false),
    );

    expect(find.text('Belum Ada Riwayat'), findsOneWidget);
    expect(find.text('Tarik ke bawah untuk menyegarkan'), findsOneWidget);
  });

  testWidgets('Header dan tile tidak overflow pada layar sempit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: HistoryHeader(
              strings: strings,
              isDark: false,
              isHighContrast: true,
              isSyncing: false,
              hasItems: true,
              onBack: () {},
              onSync: () {},
              onClearAll: () {},
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull, reason: 'header overflow');

    const scaler = TextScaler.linear(2.0);
    final extent = HistoryPhotoCard.gridExtent(
      cellWidth: 288,
      textScaler: scaler,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: scaler),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 288,
                height: extent,
                child: HistoryPhotoCard(
                  item: buildItem(),
                  strings: strings,
                  isDark: false,
                  isHighContrast: true,
                  onTap: () {},
                  onDelete: () async => true,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull, reason: 'kartu overflow');

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: const Scaffold(
            body: HistoryEmptyState(strings: strings, isDark: false),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull, reason: 'empty state overflow');
  });
}
