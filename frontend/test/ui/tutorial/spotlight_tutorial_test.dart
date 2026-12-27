import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/tutorial/spotlight_dummy_scene.dart';
import 'package:eye_lens/ui/tutorial/spotlight_tutorial_overlay.dart';
import 'package:eye_lens/ui/tutorial/spotlight_tutorial_storage.dart';

void main() {
  group('SpotlightTutorialStorage', () {
    setUp(() => SpotlightTutorialStorage.sessionShown = false);

    test('belum pernah: tampil; sudah ditandai: tidak tampil lagi', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SpotlightTutorialStorage();
      expect(await storage.shouldShow(), isTrue);
      await storage.markSeen();
      expect(await storage.shouldShow(), isFalse);
      // Sesi baru (flag sesi reset) tetap tidak tampil dari penyimpanan.
      SpotlightTutorialStorage.sessionShown = false;
      expect(await SpotlightTutorialStorage().shouldShow(), isFalse);
    });

    test('sudah pernah di penyimpanan: tidak tampil', () async {
      SharedPreferences.setMockInitialValues({
        SpotlightTutorialStorage.seenKey: true,
      });
      expect(await SpotlightTutorialStorage().shouldShow(), isFalse);
    });

    test('penyimpanan gagal: tidak ngebug, sekali per sesi', () async {
      final storage = SpotlightTutorialStorage(
        prefsProvider: () async => throw Exception('rusak'),
      );
      expect(await storage.shouldShow(), isTrue);
      await storage.markSeen();
      expect(await storage.shouldShow(), isFalse);
    });
  });

  group('SpotlightTutorialOverlay', () {
    Widget harness({
      required List<SpotlightStep> steps,
      required VoidCallback onFinished,
      required VoidCallback onSkipped,
      GlobalKey? targetKey,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 40,
                left: 40,
                child: Container(
                  key: targetKey,
                  width: 80,
                  height: 48,
                  color: Colors.teal,
                  child: const Text('Target'),
                ),
              ),
              SpotlightTutorialOverlay(
                steps: steps,
                onFinished: onFinished,
                onSkipped: onSkipped,
              ),
            ],
          ),
        ),
      );
    }

    testWidgets('tooltip dekat target, Lanjut berpindah, Mulai selesai', (
      tester,
    ) async {
      final key = GlobalKey();
      var finished = false;
      await tester.pumpWidget(
        harness(
          targetKey: key,
          steps: [
            SpotlightStep(
              title: 'Langkah satu',
              description: 'Deskripsi satu',
              targetKey: key,
            ),
            const SpotlightStep(
              title: 'Tutorial selesai',
              description: 'Deskripsi akhir',
            ),
          ],
          onFinished: () => finished = true,
          onSkipped: () {},
        ),
      );
      await tester.pump();
      expect(find.text('1 dari 2'), findsOneWidget);
      expect(find.text('Langkah satu'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);
      // Kartu di bawah target, tidak menutupi target.
      final targetRect = tester.getRect(find.byKey(key));
      final cardRect = tester.getRect(find.text('Langkah satu'));
      expect(cardRect.top, greaterThan(targetRect.bottom));

      await tester.tap(find.text('Lanjut'));
      await tester.pump();
      expect(find.text('2 dari 2'), findsOneWidget);
      expect(find.text('Mulai'), findsOneWidget);

      await tester.tap(find.text('Mulai'));
      await tester.pump();
      expect(finished, isTrue);
    });

    testWidgets('Lewati memanggil onSkipped', (tester) async {
      var skipped = false;
      await tester.pumpWidget(
        harness(
          steps: const [
            SpotlightStep(title: 'Ini EyeLens', description: 'Pengenalan'),
          ],
          onFinished: () {},
          onSkipped: () => skipped = true,
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Lewati'));
      await tester.pump();
      expect(skipped, isTrue);
    });
    testWidgets('tooltip tidak kepotong safe area bawah layar kecil', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 48, top: 24);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  top: 300,
                  left: 40,
                  right: 40,
                  height: 180,
                  child: Container(key: key, color: Colors.brown),
                ),
                SpotlightTutorialOverlay(
                  steps: [
                    SpotlightStep(
                      title: 'Preview gambar',
                      description: 'Ini foto yang kamu ambil. Periksa tulisannya sudah jelas, lalu ketuk Lanjut untuk memilih teks.',
                      targetKey: key,
                    ),
                  ],
                  onFinished: () {},
                  onSkipped: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      for (final label in ['Lewati', 'Mulai']) {
        final rect = tester.getRect(find.text(label));
        expect(rect.bottom, lessThanOrEqualTo(640 - 48), reason: label);
        expect(rect.top, greaterThanOrEqualTo(24), reason: label);
      }
    });

    testWidgets('dummy preview menampilkan UI utuh bukan foto saja', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 873);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final keys = SpotlightDummyKeys();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpotlightDummyScene(
              stepIndex: 4,
              keys: keys,
              strings: const AppStrings(isIndonesian: true),
              isDark: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('hello'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('T'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });

    testWidgets('pindah teks/gambar masih preview, lalu hasil teks', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 873);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final keys = SpotlightDummyKeys();
      Widget scene(int step) => MaterialApp(
        home: Scaffold(
          body: SpotlightDummyScene(
            stepIndex: step,
            keys: keys,
            strings: const AppStrings(isIndonesian: true),
            isDark: false,
          ),
        ),
      );
      // Langkah 7 (indeks 6): masih halaman preview gambar, tombol T.
      await tester.pumpWidget(scene(6));
      await tester.pump();
      expect(find.byKey(keys.modeToggle), findsOneWidget);
      expect(find.text('T'), findsOneWidget);
      expect(find.byKey(keys.textResult), findsNothing);
      // Langkah 8 (indeks 7): halaman hasil teks.
      await tester.pumpWidget(scene(7));
      await tester.pump();
      expect(find.byKey(keys.textResult), findsOneWidget);
      expect(find.text('hello\nHola!\nkonnichiwa'), findsOneWidget);
      expect(find.text('Aa'), findsOneWidget);
    });
  });
}
