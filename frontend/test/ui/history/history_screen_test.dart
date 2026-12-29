import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_screen.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';

/// Provider tiruan: mencatat aksi layar tanpa SQLite maupun jaringan.
class _FakeHistoryProvider extends ChangeNotifier implements HistoryProvider {
  _FakeHistoryProvider(
    List<HistoryModel> items, {
    this.errorMessage,
    this.actionSucceeds = true,
  }) : _items = [...items];

  final List<HistoryModel> _items;
  final bool actionSucceeds;
  final List<int> deleted = [];
  int clearCalls = 0;
  int loadCalls = 0;
  int syncCalls = 0;

  @override
  final String? errorMessage;

  @override
  List<HistoryModel> get items => _items;

  @override
  bool get hasItems => _items.isNotEmpty;

  @override
  bool get isLoading => false;

  @override
  int get totalCount => _items.length;

  @override
  int get filteredCount => _items.length;

  @override
  HistoryTimeFilter get timeFilter => HistoryTimeFilter.all;

  @override
  HistoryViewMode get viewMode => HistoryViewMode.list;

  @override
  Future<void> loadRiwayat() async => loadCalls++;

  @override
  Future<bool> syncToServer() async {
    syncCalls++;
    return true;
  }

  @override
  Future<bool> deleteRiwayat(int idRiwayat) async {
    deleted.add(idRiwayat);
    return actionSucceeds;
  }

  @override
  Future<bool> clearAll() async {
    clearCalls++;
    return actionSucceeds;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const strings = AppStrings(isIndonesian: true);

  HistoryModel item({int? id = 7}) => HistoryModel(
    idRiwayat: id,
    judul: 'Catatan Belanja',
    isiTeks: 'Susu, telur, dan sayur',
    jumlahKata: 4,
    sumber: 'kamera',
    waktu: '2026-12-17T19:56:00',
    statusSinkron: 0,
  );

  Future<void> openScreen(
    WidgetTester tester,
    _FakeHistoryProvider history,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HistoryProvider>.value(value: history),
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
        ],
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> chooseDelete(WidgetTester tester) async {
    await tester.tap(find.byTooltip(strings.moreOptions));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, strings.delete));
    await tester.pumpAndSettle();
  }

  Future<void> answerDialog(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  final confirmDelete = find.widgetWithText(FilledButton, strings.delete);
  final confirmClear = find.widgetWithText(FilledButton, strings.clearAll);
  final cancel = find.widgetWithText(TextButton, strings.cancel);

  testWidgets('saat dibuka memuat riwayat lalu sinkron', (tester) async {
    final history = _FakeHistoryProvider([item()]);

    await openScreen(tester, history);

    expect(history.loadCalls, 1);
    expect(history.syncCalls, 1);
    expect(find.text('Catatan Belanja'), findsOneWidget);
  });

  testWidgets('hapus satu item setelah dikonfirmasi', (tester) async {
    final history = _FakeHistoryProvider([item()]);
    await openScreen(tester, history);

    await chooseDelete(tester);
    await answerDialog(tester, confirmDelete);

    expect(history.deleted, [7]);
    expect(find.text(strings.historyDeleteFailed), findsNothing);
  });

  testWidgets('hapus satu item dibatalkan', (tester) async {
    final history = _FakeHistoryProvider([item()]);
    await openScreen(tester, history);

    await chooseDelete(tester);
    await answerDialog(tester, cancel);

    expect(history.deleted, isEmpty);
  });

  testWidgets('gagal menghapus memberi pesan', (tester) async {
    final history = _FakeHistoryProvider([item()], actionSucceeds: false);
    await openScreen(tester, history);

    await chooseDelete(tester);
    await answerDialog(tester, confirmDelete);

    expect(find.text(strings.historyDeleteFailed), findsOneWidget);
  });

  testWidgets('item tanpa id tidak dihapus dan memberi pesan', (tester) async {
    final history = _FakeHistoryProvider([item(id: null)]);
    await openScreen(tester, history);

    await chooseDelete(tester);
    await answerDialog(tester, confirmDelete);

    expect(history.deleted, isEmpty);
    expect(find.text(strings.historyDeleteFailed), findsOneWidget);
  });

  testWidgets('hapus semua setelah dikonfirmasi', (tester) async {
    final history = _FakeHistoryProvider([item()]);
    await openScreen(tester, history);

    await tester.tap(find.byTooltip(strings.clearAll));
    await tester.pumpAndSettle();
    await answerDialog(tester, confirmClear);

    expect(history.clearCalls, 1);
  });

  testWidgets('hapus semua dibatalkan', (tester) async {
    final history = _FakeHistoryProvider([item()]);
    await openScreen(tester, history);

    await tester.tap(find.byTooltip(strings.clearAll));
    await tester.pumpAndSettle();
    await answerDialog(tester, cancel);

    expect(history.clearCalls, 0);
  });

  testWidgets('gagal hapus semua memberi pesan', (tester) async {
    final history = _FakeHistoryProvider([item()], actionSucceeds: false);
    await openScreen(tester, history);

    await tester.tap(find.byTooltip(strings.clearAll));
    await tester.pumpAndSettle();
    await answerDialog(tester, confirmClear);

    expect(find.text(strings.historyClearFailed), findsOneWidget);
  });

  testWidgets('gagal memuat menampilkan galat dan bisa dicoba lagi', (
    tester,
  ) async {
    final history = _FakeHistoryProvider(
      const [],
      errorMessage: 'Gagal memuat riwayat',
    );
    await openScreen(tester, history);

    expect(find.text(strings.historyLoadFailed), findsOneWidget);

    await tester.tap(find.text(strings.retry));
    await tester.pumpAndSettle();

    expect(history.loadCalls, 2);
    expect(history.syncCalls, 2);
  });
}
