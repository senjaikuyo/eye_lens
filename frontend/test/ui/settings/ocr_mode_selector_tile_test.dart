import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/settings/widgets/ocr_mode_selector_tile.dart';
import 'package:eye_lens/ui/shared/app_segmented_control.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester, {
    required String selectedMode,
    required ValueChanged<String> onModeSelected,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OcrModeSelectorTile(
            isDark: false,
            isHighContrast: false,
            strings: const AppStrings(isIndonesian: true),
            selectedMode: selectedMode,
            onModeSelected: onModeSelected,
          ),
        ),
      ),
    );
  }

  group('OcrModeSelectorTile', () {
    testWidgets('menampilkan segmented Otomatis dan Offline', (tester) async {
      await pumpTile(tester, selectedMode: 'offline', onModeSelected: (_) {});

      expect(find.byType(AppSegmentedControl<String>), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('Otomatis'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Mode OCR'), findsOneWidget);
      expect(find.textContaining('Menggunakan OCR'), findsNothing);
    });

    testWidgets('mengetuk Otomatis memilih mode otomatis', (tester) async {
      String? selected;
      await pumpTile(
        tester,
        selectedMode: 'offline',
        onModeSelected: (mode) => selected = mode,
      );

      await tester.tap(find.text('Otomatis'));
      await tester.pumpAndSettle();

      expect(selected, 'otomatis');
    });

    testWidgets('mode tidak dikenal jatuh ke Otomatis (default)', (
      tester,
    ) async {
      await pumpTile(tester, selectedMode: 'online', onModeSelected: (_) {});

      final control = tester.widget<AppSegmentedControl<String>>(
        find.byType(AppSegmentedControl<String>),
      );
      expect(control.selected, 'otomatis');
    });
  });
}
