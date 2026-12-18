import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_bar.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_empty_state.dart';
import 'package:eye_lens/ui/history/widgets/history_view_toggle.dart';

void main() {
  const strings = AppStrings(isIndonesian: true);

  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  }

  HistoryFilterBar buildBar({
    HistoryTimeFilter timeFilter = HistoryTimeFilter.all,
    HistoryViewMode viewMode = HistoryViewMode.photo,
    ValueChanged<HistoryTimeFilter>? onTimeFilterChanged,
    ValueChanged<HistoryViewMode>? onViewModeChanged,
    int filteredCount = 24,
    int totalCount = 24,
    bool isDark = false,
    bool isHighContrast = false,
  }) {
    return HistoryFilterBar(
      timeFilter: timeFilter,
      filteredCount: filteredCount,
      totalCount: totalCount,
      viewMode: viewMode,
      strings: strings,
      isDark: isDark,
      isHighContrast: isHighContrast,
      onTimeFilterChanged: onTimeFilterChanged ?? (_) {},
      onViewModeChanged: onViewModeChanged ?? (_) {},
    );
  }

  group('HistoryFilterBar', () {
    testWidgets('menampilkan satu ikon filter, jumlah, dan toggle tampilan', (
      tester,
    ) async {
      await pump(tester, buildBar());

      expect(find.byTooltip('Filter'), findsOneWidget);
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
      expect(find.text('Semua'), findsNothing);
      expect(find.text('Hari ini'), findsNothing);
      expect(find.text('Minggu ini'), findsNothing);
      expect(find.text('Bulan ini'), findsNothing);
      expect(find.text('24 riwayat'), findsOneWidget);
      expect(find.byTooltip('Tampilan foto'), findsOneWidget);
      expect(find.byTooltip('Tampilan daftar'), findsOneWidget);
    });

    testWidgets(
      'ikon filter membuka pilihan waktu dan langsung menerapkan pilihan',
      (tester) async {
        HistoryTimeFilter? selected;
        await pump(
          tester,
          buildBar(onTimeFilterChanged: (value) => selected = value),
        );

        await tester.tap(find.byTooltip('Filter'));
        await tester.pumpAndSettle();

        expect(find.text('Filter Riwayat'), findsOneWidget);
        expect(find.text('Semua'), findsOneWidget);
        expect(find.text('Hari ini'), findsOneWidget);
        expect(find.text('Minggu ini'), findsOneWidget);
        expect(find.text('Bulan ini'), findsOneWidget);

        await tester.tap(find.text('Minggu ini'));
        await tester.pumpAndSettle();
        expect(selected, HistoryTimeFilter.thisWeek);
        expect(find.text('Filter Riwayat'), findsNothing);

        await tester.tap(find.byTooltip('Filter'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bulan ini'));
        await tester.pumpAndSettle();
        expect(selected, HistoryTimeFilter.thisMonth);
        expect(find.text('Filter Riwayat'), findsNothing);
      },
    );

    testWidgets('menampilkan jumlah hasil saat filter waktu aktif', (
      tester,
    ) async {
      await pump(
        tester,
        buildBar(
          timeFilter: HistoryTimeFilter.today,
          filteredCount: 8,
          totalCount: 24,
        ),
      );

      expect(find.text('Menampilkan 8 dari 24 riwayat'), findsOneWidget);
    });

    testWidgets('toggle tampilan memanggil callback mode daftar dan foto', (
      tester,
    ) async {
      HistoryViewMode? selected;
      await pump(
        tester,
        buildBar(onViewModeChanged: (value) => selected = value),
      );

      await tester.tap(find.byTooltip('Tampilan daftar'));
      expect(selected, HistoryViewMode.list);

      selected = null;
      await pump(
        tester,
        buildBar(
          viewMode: HistoryViewMode.list,
          onViewModeChanged: (value) => selected = value,
        ),
      );
      await tester.tap(find.byTooltip('Tampilan foto'));
      expect(selected, HistoryViewMode.photo);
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
              body: buildBar(
                timeFilter: HistoryTimeFilter.thisMonth,
                viewMode: HistoryViewMode.list,
                filteredCount: 8,
                totalCount: 24,
                isHighContrast: true,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull, reason: 'filter bar overflow');
    });
  });

  group('HistoryViewToggle', () {
    testWidgets('menampilkan kedua ikon dan mode terpilih', (tester) async {
      HistoryViewMode? selected;
      await pump(
        tester,
        HistoryViewToggle(
          mode: HistoryViewMode.list,
          onChanged: (value) => selected = value,
          strings: strings,
          isDark: false,
          isHighContrast: false,
        ),
      );

      expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
      expect(find.byIcon(Icons.view_list_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Tampilan daftar'), findsOneWidget);
      expect(find.bySemanticsLabel('Tampilan foto'), findsOneWidget);

      await tester.tap(find.byTooltip('Tampilan foto'));
      expect(selected, HistoryViewMode.photo);
    });
  });

  group('HistoryFilterEmptyState', () {
    testWidgets('menampilkan pesan dan tombol lihat semua', (tester) async {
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
        find.text(
          'Coba pilih periode waktu lain atau tampilkan semua riwayat.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Lihat semua'));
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
