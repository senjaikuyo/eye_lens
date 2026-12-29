import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/settings/widgets/language_sheet.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';

void main() {
  const strings = AppStrings(isIndonesian: true);

  late List<String> selected;
  late int downloadTaps;

  setUp(() {
    selected = [];
    downloadTaps = 0;
  });

  Future<void> openSheet(
    WidgetTester tester, {
    bool isDark = false,
    bool indonesianVoice = true,
    bool englishVoice = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => LanguageBottomSheet.show(
                context,
                strings: strings,
                isDark: isDark,
                selectedLanguage: 'Auto',
                onLanguageSelected: selected.add,
                indonesianVoiceAvailable: indonesianVoice,
                englishVoiceAvailable: englishVoice,
                onDownloadVoiceTap: () => downloadTaps++,
              ),
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
  }

  for (final option in {
    'Auto': strings.speechLanguageAuto,
    'Indonesia': 'Indonesia',
    'English': 'English',
  }.entries) {
    testWidgets('memilih ${option.key} mengirim pilihan lalu menutup', (
      tester,
    ) async {
      await openSheet(tester);

      await tester.tap(find.text(option.value));
      await tester.pumpAndSettle();

      expect(selected, [option.key]);
      expect(find.text(strings.speechLanguage), findsNothing);
    });
  }

  testWidgets('tombol tutup tidak mengubah pilihan', (tester) async {
    await openSheet(tester);

    await tester.tap(find.byIcon(AppIcons.close));
    await tester.pumpAndSettle();

    expect(selected, isEmpty);
    expect(find.text(strings.speechLanguage), findsNothing);
  });

  testWidgets('paket suara lengkap tidak menampilkan tombol unduh', (
    tester,
  ) async {
    await openSheet(tester);

    expect(find.text(strings.voicePackMissingBadge), findsNothing);
    expect(find.text(strings.downloadVoicePack), findsNothing);
  });

  testWidgets('paket suara hilang diberi tanda dan bisa diunduh', (
    tester,
  ) async {
    await openSheet(
      tester,
      isDark: true,
      indonesianVoice: false,
      englishVoice: false,
    );

    expect(find.text(strings.voicePackMissingBadge), findsNWidgets(2));

    await tester.ensureVisible(find.text(strings.downloadVoicePack));
    await tester.tap(find.text(strings.downloadVoicePack));
    await tester.pumpAndSettle();

    expect(downloadTaps, 1);
    expect(find.text(strings.speechLanguage), findsNothing);
  });
}
