import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/ocr_engine_badge.dart';
import 'package:eye_lens/ui/speech/widgets/speech_top_action_bar.dart';

void main() {
  Future<void> pumpBadge(
    WidgetTester tester, {
    required bool isOnline,
    required bool isDark,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: OcrEngineBadge(isOnline: isOnline, isDark: isDark),
          ),
        ),
      ),
    );
  }

  testWidgets('badge Online terang: teks persis dan warna status hijau', (
    tester,
  ) async {
    await pumpBadge(tester, isOnline: true, isDark: false);

    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Offline'), findsNothing);
    final text = tester.widget<Text>(find.text('Online'));
    expect(text.style?.color, AppColors.statusSyncedLight);
  });

  testWidgets('badge Offline terang: teks persis dan warna status amber', (
    tester,
  ) async {
    await pumpBadge(tester, isOnline: false, isDark: false);

    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Online'), findsNothing);
    final text = tester.widget<Text>(find.text('Offline'));
    expect(text.style?.color, AppColors.statusPendingLight);
  });

  testWidgets('badge gelap memakai warna status dark', (tester) async {
    await pumpBadge(tester, isOnline: true, isDark: true);
    var text = tester.widget<Text>(find.text('Online'));
    expect(text.style?.color, AppColors.statusSyncedDark);

    await pumpBadge(tester, isOnline: false, isDark: true);
    text = tester.widget<Text>(find.text('Offline'));
    expect(text.style?.color, AppColors.statusPendingDark);
  });

  testWidgets('app bar hasil baca menampilkan badge di antara back dan Aa', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpeechTopActionBar(
            isDark: false,
            strings: const AppStrings(isIndonesian: true),
            usedOnlineOcr: false,
            onBackPressed: () {},
            onAppearancePressed: () {},
            onSettingsTap: () {},
            onFeedbackTap: () {},
            onFaqTap: () {},
          ),
        ),
      ),
    );

    expect(find.byType(OcrEngineBadge), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Aa'), findsOneWidget);
    final badgeX = tester.getCenter(find.byType(OcrEngineBadge)).dx;
    final aaX = tester.getCenter(find.text('Aa')).dx;
    expect(badgeX, lessThan(aaX));
  });

  testWidgets('app bar tanpa info mesin tidak menampilkan badge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpeechTopActionBar(
            isDark: false,
            strings: const AppStrings(isIndonesian: true),
            onBackPressed: () {},
            onAppearancePressed: () {},
            onSettingsTap: () {},
            onFeedbackTap: () {},
            onFaqTap: () {},
          ),
        ),
      ),
    );

    expect(find.byType(OcrEngineBadge), findsNothing);
  });
}
