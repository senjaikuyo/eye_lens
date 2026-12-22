import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/settings_screen.dart';

Widget createTestSettingsApp({
  required double textScaleFactor,
  double width = 400,
  double height = 800,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
      ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          textScaler: TextScaler.linear(textScaleFactor),
          size: Size(width, height),
        ),
        child: const SettingsScreen(),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SettingsScreen Font Scale & Switch Tests', () {
    testWidgets(
      '1. Skala font 1.0x merender sakelar tanpa overflow dan dapat ditekan',
      (tester) async {
        await tester.pumpWidget(createTestSettingsApp(textScaleFactor: 1.0));
        await tester.pumpAndSettle();

        final switchFinder = find.byType(Switch).last;
        expect(find.byType(Switch), findsNWidgets(2));

        final switchWidget = tester.widget<Switch>(switchFinder);
        expect(switchWidget.value, isTrue);

        await tester.ensureVisible(switchFinder);
        await tester.pumpAndSettle();
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();

        final updatedSwitch = tester.widget<Switch>(switchFinder);
        expect(updatedSwitch.value, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '2. Skala font 1.5x merender sakelar tanpa overflow dan dapat ditekan',
      (tester) async {
        await tester.pumpWidget(createTestSettingsApp(textScaleFactor: 1.5));
        await tester.pumpAndSettle();

        final switchFinder = find.byType(Switch).last;
        expect(find.byType(Switch), findsNWidgets(2));

        final switchWidget = tester.widget<Switch>(switchFinder);
        expect(switchWidget.value, isTrue);

        await tester.ensureVisible(switchFinder);
        await tester.pumpAndSettle();
        await tester.tap(switchFinder);
        await tester.pumpAndSettle();

        final updatedSwitch = tester.widget<Switch>(switchFinder);
        expect(updatedSwitch.value, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '3. Layar sempit dengan skala 2.0x tidak overflow pada pill tema/bahasa',
      (tester) async {
        await tester.pumpWidget(
          createTestSettingsApp(
            textScaleFactor: 2.0,
            width: 320,
            height: 800,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Terang'), findsOneWidget);
        expect(find.text('Gelap'), findsOneWidget);
        expect(find.text('Sistem'), findsOneWidget);
        expect(find.text('Indonesian'), findsOneWidget);
        expect(find.text('English'), findsOneWidget);
      },
    );
  });
}
