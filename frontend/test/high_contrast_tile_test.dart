import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/appearance/screen/widgets/high_contrast_tile.dart';

void main() {
  Future<bool> pumpTile(
    WidgetTester tester, {
    required bool initial,
    required void Function(bool) onToggle,
  }) async {
    var value = initial;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return HighContrastTile(
                isDark: false,
                isHighContrast: value,
                label: 'Kontras Tinggi',
                onToggle: () {
                  value = !value;
                  onToggle(value);
                  setState(() {});
                },
              );
            },
          ),
        ),
      ),
    );
    return value;
  }

  group('HighContrastTile', () {
    testWidgets('mengetuk label mengubah On/Off', (tester) async {
      var toggled = false;
      await pumpTile(
        tester,
        initial: false,
        onToggle: (value) => toggled = value,
      );

      expect(find.text('Off'), findsOneWidget);

      await tester.tap(find.text('Kontras Tinggi'));
      await tester.pumpAndSettle();

      expect(toggled, isTrue);
      expect(find.text('On'), findsOneWidget);
      expect(find.text('Off'), findsNothing);
    });

    testWidgets('mengetuk ikon juga mengubah nilai', (tester) async {
      var toggled = false;
      await pumpTile(
        tester,
        initial: false,
        onToggle: (value) => toggled = value,
      );

      await tester.tap(find.byIcon(Icons.contrast_rounded));
      await tester.pumpAndSettle();

      expect(toggled, isTrue);
    });

    testWidgets('mengetuk pil On/Off hanya mengubah sekali', (tester) async {
      var calls = 0;
      var value = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return HighContrastTile(
                  isDark: false,
                  isHighContrast: value,
                  label: 'Kontras Tinggi',
                  onToggle: () {
                    calls++;
                    value = !value;
                    setState(() {});
                  },
                );
              },
            ),
          ),
        ),
      );

      // Pil sengaja diabaikan dari hit test agar ketukan diteruskan ke blok.
      // Tap apa pun di dalam blok harus menghasilkan tepat satu toggle, jadi
      // tidak mungkin terjadi On -> Off -> On dalam satu ketukan.
      await tester.tap(
        find.byIcon(Icons.contrast_rounded),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(find.text('On'), findsOneWidget);
    });

    testWidgets('mengetuk area padding di blok tetap mengubah nilai', (
      tester,
    ) async {
      var toggled = false;
      await pumpTile(
        tester,
        initial: false,
        onToggle: (value) => toggled = value,
      );

      // Titik di sisi kiri blok, di luar ikon dan teks (area padding).
      final tileRect = tester.getRect(find.byType(HighContrastTile));
      await tester.tapAt(
        Offset(tileRect.left + 3, tileRect.center.dy),
      );
      await tester.pumpAndSettle();

      expect(toggled, isTrue);
    });

    testWidgets('state awal On tidak terbalik saat dibangun ulang', (
      tester,
    ) async {
      await pumpTile(tester, initial: true, onToggle: (_) {});
      expect(find.text('On'), findsOneWidget);
      expect(find.text('Off'), findsNothing);
    });
  });
}
