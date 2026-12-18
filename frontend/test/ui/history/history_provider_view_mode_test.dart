import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/history_view_preferences.dart';

class _FakeViewPreferences extends HistoryViewPreferences {
  _FakeViewPreferences(this.stored);

  HistoryViewMode stored;

  @override
  Future<HistoryViewMode> load() async => stored;

  @override
  Future<void> save(HistoryViewMode mode) async {
    stored = mode;
  }
}

void main() {
  test('provider memulihkan pilihan tampilan yang tersimpan', () async {
    final preferences = _FakeViewPreferences(HistoryViewMode.list);
    final provider = HistoryProvider(viewPreferences: preferences);
    addTearDown(provider.dispose);

    await Future<void>.delayed(Duration.zero);

    expect(provider.viewMode, HistoryViewMode.list);
  });

  test('setViewMode memperbarui state dan menyimpan preferensi', () async {
    final preferences = _FakeViewPreferences(HistoryViewMode.photo);
    final provider = HistoryProvider(viewPreferences: preferences);
    addTearDown(provider.dispose);

    await provider.setViewMode(HistoryViewMode.list);

    expect(provider.viewMode, HistoryViewMode.list);
    expect(preferences.stored, HistoryViewMode.list);
  });
}
