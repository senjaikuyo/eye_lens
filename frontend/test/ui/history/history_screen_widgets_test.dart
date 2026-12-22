import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/ui/history/history_month_grouper.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/widgets/history_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_header.dart';
import 'package:eye_lens/ui/history/widgets/history_list_item.dart';
import 'package:eye_lens/ui/history/widgets/history_photo_card.dart';
import 'package:eye_lens/ui/history/widgets/history_screen_body.dart';

/// Store uji yang mengembalikan file tanpa IO asinkron agar FutureBuilder
/// dapat diselesaikan hanya dengan pump di widget test.
class _FakePhotoStore extends RiwayatPhotoStore {
  _FakePhotoStore(this.file);

  final File file;

  @override
  Future<File?> fileFor(String? storedName) async => file;
}

class _FakeHistoryProvider extends ChangeNotifier implements HistoryProvider {
  _FakeHistoryProvider(this._items, {this.viewMode = HistoryViewMode.photo});

  final List<HistoryModel> _items;

  @override
  final HistoryViewMode viewMode;

  @override
  List<HistoryModel> get items => _items;

  @override
  bool get hasItems => _items.isNotEmpty;

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  void resetFilters() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const strings = AppStrings(isIndonesian: true);
  final refNow = DateTime(2026, 12, 18, 9, 0);

  // PNG 1x1 transparan yang valid.
  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  HistoryModel buildItem({
    int status = 0,
    String source = 'kamera',
    String? fotoPath,
    String waktu = '2026-12-17T19:56:00',
  }) {
    return HistoryModel(
      idRiwayat: 1,
      judul: 'Catatan Belanja',
      isiTeks: 'Susu, telur, dan sayur',
      jumlahKata: 125,
      sumber: source,
      waktu: waktu,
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

  group('history_month_grouper', () {
    test('mengelompokkan riwayat per bulan dengan label Bulan ini', () {
      final items = [
        buildItem(waktu: '2026-12-18T08:00:00'),
        buildItem(waktu: '2026-12-17T19:56:00'),
        buildItem(waktu: '2026-11-29T20:25:00'),
      ];

      final sections = groupHistoryByMonth(
        items,
        strings: strings,
        now: refNow,
      );

      expect(sections.length, 2);
      expect(sections[0].title, 'Bulan ini');
      expect(sections[0].items.length, 2);
      expect(sections[1].title, 'November 2026');
      expect(sections[1].items.length, 1);
    });

    test('formatHistoryCardTime memformat hari ini, kemarin, dan tanggal', () {
      expect(
        formatHistoryCardTime(
          DateTime(2026, 12, 18, 8, 5),
          strings: strings,
          now: refNow,
        ),
        'Hari ini, 08.05',
      );
      expect(
        formatHistoryCardTime(
          DateTime(2026, 12, 17, 19, 56),
          strings: strings,
          now: refNow,
        ),
        'Kemarin, 19.56',
      );
      expect(
        formatHistoryCardTime(
          DateTime(2026, 11, 29, 20, 25),
          strings: strings,
          now: refNow,
        ),
        '29 Nov, 20.25',
      );
    });
  });

  testWidgets(
    'HistoryPhotoCard menampilkan timestamp, fallback ikon, dan opsi sheet',
    (tester) async {
      await pumpCard(
        tester,
        HistoryPhotoCard(
          item: buildItem(),
          strings: strings,
          isDark: false,
          isHighContrast: false,
          onTap: () {},
          onDelete: () async => true,
          now: refNow,
        ),
      );

      expect(find.text('Kemarin, 19.56'), findsOneWidget);
      expect(find.byTooltip('Opsi lainnya'), findsOneWidget);
      expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      await tester.tap(find.byTooltip('Opsi lainnya'));
      await tester.pumpAndSettle();

      expect(find.text('Catatan Belanja'), findsOneWidget);
      expect(find.textContaining('125 kata'), findsOneWidget);
      expect(find.textContaining('tersinkron'), findsNothing);
      expect(find.text('Buka & Bacakan'), findsOneWidget);
      expect(find.text('Hapus'), findsOneWidget);
      expect(find.byIcon(AppIcons.clear), findsOneWidget);
    },
  );

  testWidgets(
    'HistoryPhotoCard menampilkan sumber galeri tanpa status sinkron di sheet',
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
          now: refNow,
        ),
      );

      expect(find.byIcon(Icons.photo_library_outlined), findsOneWidget);

      await tester.tap(find.byTooltip('Opsi lainnya'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tersinkron'), findsNothing);
      expect(find.textContaining('Galeri'), findsOneWidget);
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
                  now: refNow,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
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
        now: refNow,
      ),
    );

    await tester.tap(find.byIcon(Icons.photo_camera_outlined));
    expect(opened, 1);

    await tester.tap(find.byTooltip('Opsi lainnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
  });

  testWidgets('HistoryHeader hanya menampilkan aksi hapus saat ada item', (
    tester,
  ) async {
    var clearTapped = 0;
    var backTapped = 0;

    Widget header({bool hasItems = true, bool isDark = false}) {
      return HistoryHeader(
        strings: strings,
        isDark: isDark,
        isHighContrast: false,
        hasItems: hasItems,
        onBack: () => backTapped++,
        onClearAll: () => clearTapped++,
      );
    }

    await pump(tester, header());

    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.byTooltip('Hapus Semua'), findsOneWidget);
    expect(find.byIcon(AppIcons.clear), findsOneWidget);
    final clearIcon = tester.widget<Icon>(find.byIcon(AppIcons.clear));
    expect(clearIcon.color, AppColors.clearActionRed);

    await pump(tester, header(isDark: true));
    final darkClearIcon = tester.widget<Icon>(find.byIcon(AppIcons.clear));
    expect(darkClearIcon.color, const Color(0xFFFF6B6B));

    expect(find.byTooltip('Sinkronkan sekarang'), findsNothing);
    expect(find.byTooltip('Isi data dummy'), findsNothing);
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
    expect(find.byIcon(Icons.science_rounded), findsNothing);

    await tester.tap(find.byTooltip('Hapus Semua'));
    expect(clearTapped, 1);

    await pump(tester, header(hasItems: false));

    expect(find.byTooltip('Hapus Semua'), findsNothing);
    expect(find.byTooltip('Sinkronkan sekarang'), findsNothing);
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
    expect(find.byIcon(Icons.science_rounded), findsNothing);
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
              hasItems: true,
              onBack: () {},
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
                  now: refNow,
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

  testWidgets('HistoryScreenBody menampilkan 2 kolom sejajar di layar 360dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = _FakeHistoryProvider([
      buildItem(waktu: '2026-12-18T08:00:00'),
      buildItem(waktu: '2026-12-17T19:56:00'),
    ]);

    await pump(
      tester,
      HistoryScreenBody(
        strings: strings,
        isDark: false,
        isHighContrast: false,
        historyProvider: provider,
        onRefresh: () async {},
        onOpenItem: (_) {},
        onDeleteItem: (_) async => true,
        now: refNow,
      ),
    );

    expect(find.text('Bulan ini'), findsOneWidget);
    final cards = find.byType(HistoryPhotoCard);
    expect(cards, findsNWidgets(2));
    final firstRect = tester.getRect(cards.at(0));
    final secondRect = tester.getRect(cards.at(1));
    expect(firstRect.top, secondRect.top);
    expect(secondRect.left, greaterThan(firstRect.left));
  });

  testWidgets(
    'HistoryScreenBody mode daftar hanya menampilkan judul dan waktu',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final provider = _FakeHistoryProvider([
        buildItem(waktu: '2026-12-18T08:00:00', status: 1),
        buildItem(
          waktu: '2026-12-17T19:56:00',
          source: 'galeri',
          fotoPath: 'foto.jpg',
        ),
      ], viewMode: HistoryViewMode.list);

      await pump(
        tester,
        HistoryScreenBody(
          strings: strings,
          isDark: false,
          isHighContrast: false,
          historyProvider: provider,
          onRefresh: () async {},
          onOpenItem: (_) {},
          onDeleteItem: (_) async => true,
          now: refNow,
        ),
      );

      expect(find.byType(HistoryListItem), findsNWidgets(2));
      expect(find.byType(HistoryPhotoCard), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
      expect(find.byIcon(Icons.photo_library_outlined), findsNothing);
      expect(find.text('Catatan Belanja'), findsNWidgets(2));
      expect(find.text('Hari ini, 08.00'), findsOneWidget);
      expect(find.text('Kemarin, 19.56'), findsOneWidget);
      expect(find.textContaining('Tersinkron'), findsNothing);
      expect(find.textContaining('Galeri'), findsNothing);
    },
  );

  testWidgets('HistoryListItem meneruskan aksi buka dan hapus', (tester) async {
    var opened = 0;
    var deleted = 0;

    await pump(
      tester,
      HistoryListItem(
        item: buildItem(),
        strings: strings,
        isDark: false,
        isHighContrast: false,
        onTap: () => opened++,
        onDelete: () async {
          deleted++;
          return true;
        },
        now: refNow,
      ),
    );

    await tester.tap(find.text('Catatan Belanja'));
    expect(opened, 1);

    await tester.tap(find.byTooltip('Opsi lainnya'));
    await tester.pumpAndSettle();
    expect(find.text('Buka & Bacakan'), findsOneWidget);
    expect(find.textContaining('Belum tersinkron'), findsNothing);
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
  });
}
