import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/history_view_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('default tampilan adalah foto', () async {
    final preferences = HistoryViewPreferences();

    expect(await preferences.load(), HistoryViewMode.photo);
  });

  test('menyimpan dan memuat kembali pilihan tampilan daftar', () async {
    final preferences = HistoryViewPreferences();

    await preferences.save(HistoryViewMode.list);

    expect(await preferences.load(), HistoryViewMode.list);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(HistoryViewPreferences.storageKey),
      HistoryViewMode.list.name,
    );
  });

  test('nilai tersimpan yang tidak dikenal kembali ke tampilan foto', () async {
    SharedPreferences.setMockInitialValues({
      HistoryViewPreferences.storageKey: 'grid-baru',
    });
    final preferences = HistoryViewPreferences();

    expect(await preferences.load(), HistoryViewMode.photo);
  });
}
