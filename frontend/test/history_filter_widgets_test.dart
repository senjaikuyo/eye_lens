import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/history/logic/history_filter.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_bar.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/features/history/screen/widgets/history_filter_sheet.dart';

void main() {
  const strings = AppStrings(isIndonesian: true);

  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  }

  group('HistoryFilterBar', () {
    testWidgets('menampilkan jumlah riwayat tanpa filter', (tester) async {
      var opened = 0;

      await pump(
        tester,
        HistoryFilterBar(
          filter: const HistoryFilter(),
          filteredCount: 24,
          totalCount: 24,
          strings: strings,
          isDark: false,
          isHighContrast: false,
          onOpenFilter: () => opened++,
          onReset: () {},
        ),
      );

      expect(find.text('Filter'), findsOneWidget);
      expect(find.text('24 riwayat'), findsOneWidget);
      expect(find.byTooltip('Reset filter'), findsNothing);

      await tester.tap(find.text('Filter'));
      expect(opened, 1);
    });

    testWidgets('menampilkan ringkasan, jumlah hasil, dan aksi reset', (
      tester,
    ) async {
      var reset = 0;
      const filter = HistoryFilter(
        source: HistorySourceFilter.gallery,
        date: HistoryDateFilter.today,
        sync: HistorySyncFilter.notSynced,
      );

      await pump(
        tester,
        HistoryFilterBar(
          filter: filter,
          filteredCount: 8,
          totalCount: 24,
          strings: strings,
          isDark: true,
          isHighContrast: false,
          onOpenFilter: () {},
          onReset: () => reset++,
        ),
      );

      expect(find.text('Filter (3)'), findsOneWidget);
      expect(find.text('Galeri • Hari ini • Belum tersinkron'), findsOneWidget);
      expect(find.text('Menampilkan 8 dari 24 riwayat'), findsOneWidget);

      await tester.tap(find.byTooltip('Reset filter'));
      expect(reset, 1);
    });

    testWidgets('tidak overflow pada layar sempit dan teks besar', (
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
              body: HistoryFilterBar(
                filter: const HistoryFilter(
                  source: HistorySourceFilter.gallery,
                  date: HistoryDateFilter.last30Days,
                  sync: HistorySyncFilter.synced,
                ),
                filteredCount: 8,
                totalCount: 24,
                strings: strings,
                isDark: false,
                isHighContrast: true,
                onOpenFilter: () {},
                onReset: () {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull, reason: 'filter bar overflow');
    });
  });

  group('HistoryFilterSheet', () {
    testWidgets('mengembalikan kombinasi filter yang dipilih', (tester) async {
      HistoryFilter? applied;

      await pump(
        tester,
        HistoryFilterSheet(
          initialFilter: const HistoryFilter(),
          strings: strings,
          isDark: false,
          isHighContrast: false,
          onApply: (filter) => applied = filter,
          onClose: () {},
        ),
      );

      await tester.tap(find.text('Galeri'));
      await tester.tap(find.text('Hari ini'));
      await tester.tap(find.text('Belum tersinkron'));
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan'));

      expect(
        applied,
        const HistoryFilter(
          source: HistorySourceFilter.gallery,
          date: HistoryDateFilter.today,
          sync: HistorySyncFilter.notSynced,
        ),
      );
    });

    testWidgets('reset mengembalikan semua pilihan ke default', (tester) async {
      HistoryFilter? applied;

      await pump(
        tester,
        HistoryFilterSheet(
          initialFilter: const HistoryFilter(
            source: HistorySourceFilter.camera,
            date: HistoryDateFilter.last7Days,
            sync: HistorySyncFilter.synced,
          ),
          strings: strings,
          isDark: true,
          isHighContrast: false,
          onApply: (filter) => applied = filter,
          onClose: () {},
        ),
      );

      await tester.ensureVisible(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.ensureVisible(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan'));

      expect(applied, const HistoryFilter());
    });

    testWidgets('tidak overflow pada layar sempit dan teks besar', (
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
              body: HistoryFilterSheet(
                initialFilter: const HistoryFilter(),
                strings: strings,
                isDark: false,
                isHighContrast: true,
                onApply: (_) {},
                onClose: () {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull, reason: 'filter sheet overflow');
    });
  });

  group('HistoryFilterEmptyState', () {
    testWidgets('menampilkan pesan dan tombol reset', (tester) async {
      var reset = 0;

      await pump(
        tester,
        HistoryFilterEmptyState(
          strings: strings,
          isDark: false,
          isHighContrast: false,
          onReset: () => reset++,
        ),
      );

      expect(find.text('Tidak ada riwayat yang cocok'), findsOneWidget);
      expect(
        find.text('Coba ubah atau reset filter untuk melihat item lainnya.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Reset'));
      expect(reset, 1);
    });

    testWidgets('tidak overflow pada layar sempit dan teks besar', (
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
              body: HistoryFilterEmptyState(
                strings: strings,
                isDark: false,
                isHighContrast: true,
                onReset: () {},
              ),
            ),
          ),
        ),
      );

      expect(
        tester.takeException(),
        isNull,
        reason: 'filter empty state overflow',
      );
    });
  });
}
