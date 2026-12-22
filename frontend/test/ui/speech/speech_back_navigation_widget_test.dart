import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/ui/speech/speech_screen.dart';
import 'package:eye_lens/ui/speech/widgets/speech_mode_toggle_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // TTS tidak punya implementasi native di lingkungan test; balas semua
  // pemanggilan agar layar bisa dibangun tanpa MissingPluginException.
  void mockTtsChannel() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
          call,
        ) async {
          switch (call.method) {
            case 'speak':
            case 'stop':
            case 'pause':
            case 'setLanguage':
            case 'setSpeechRate':
            case 'setVolume':
            case 'setPitch':
              return 1;
            default:
              return 1;
          }
        });
  }

  setUpAll(() async {
    mockTtsChannel();
    sqfliteFfiInit();
    final tempDir = await Directory.systemTemp.createTemp('eyelens_back_test');
    // No-isolate agar query SQLite selesai dalam microtask test tanpa
    // meninggalkan timer lock sqflite di akhir widget test.
    await databaseFactoryFfiNoIsolate.setDatabasesPath(tempDir.path);
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DatabaseHelper.instance.clearCurrentUser();
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  // PNG 1x1 transparan yang valid.
  final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  /// Buka SpeechScreen di atas halaman penanda agar penutupan layar terlihat.
  Future<void> pumpSpeech(
    WidgetTester tester, {
    required bool hasImage,
    bool openTextView = false,
    Uint8List? imageBytes,
  }) async {
    final authProvider = AuthProvider();
    await authProvider.load();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: authProvider),
          ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => HistoryProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SpeechScreen(
                            text: 'halo dunia',
                            hasImage: hasImage,
                            imageBytes: imageBytes,
                          ),
                        ),
                      );
                    },
                    child: const Text('OPEN_SPEECH'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN_SPEECH'));
    await tester.pumpAndSettle();

    if (openTextView) {
      // Dari mode gambar, tombol toggle menampilkan huruf "T".
      final toggle = find.byType(SpeechModeToggleButton);
      expect(toggle, findsOneWidget, reason: 'tombol toggle harus tersedia');
      await tester.tap(toggle);
      await tester.pump();
      expect(
        find.byIcon(Icons.image_outlined),
        findsOneWidget,
        reason: 'setelah toggle layar harus berada di mode teks',
      );
    }
  }

  group('back pada SpeechScreen', () {
    testWidgets('mode gambar pada layar bergambar langsung menutup layar', (
      tester,
    ) async {
      await pumpSpeech(tester, hasImage: true);
      expect(find.byType(SpeechScreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsNothing);
      expect(find.text('OPEN_SPEECH'), findsOneWidget);
    });

    testWidgets('layar tanpa gambar langsung menutup layar', (tester) async {
      await pumpSpeech(tester, hasImage: false);
      expect(find.byType(SpeechScreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsNothing);
      expect(find.text('OPEN_SPEECH'), findsOneWidget);
    });

    testWidgets(
      'dari mode teks: back kembali ke gambar, back lagi baru menutup',
      (tester) async {
        await pumpSpeech(tester, hasImage: true, openTextView: true);

        // Mode teks aktif: tombol toggle kini menampilkan ikon gambar.
        expect(find.byIcon(Icons.image_outlined), findsOneWidget);

        // Back pertama: kembali ke mode gambar, layar tetap terbuka.
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();

        expect(find.byType(SpeechScreen), findsOneWidget);
        expect(find.byIcon(Icons.image_outlined), findsNothing);

        // Back kedua: baru menutup layar.
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();

        expect(find.byType(SpeechScreen), findsNothing);
        expect(find.text('OPEN_SPEECH'), findsOneWidget);
      },
    );

    testWidgets('back sistem dari mode teks juga kembali ke gambar dulu', (
      tester,
    ) async {
      await pumpSpeech(tester, hasImage: true, openTextView: true);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);

      // Simulasi tombol back Android.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsNothing);
      expect(find.text('OPEN_SPEECH'), findsOneWidget);
    });

    testWidgets('back sistem dari mode gambar langsung menutup layar', (
      tester,
    ) async {
      await pumpSpeech(tester, hasImage: true);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsNothing);
      expect(find.text('OPEN_SPEECH'), findsOneWidget);
    });
  });

  testWidgets(
    'riwayat berfoto tanpa OCR dibuka di mode teks dan toggle menampilkan foto',
    (tester) async {
      // Riwayat hanya menyimpan teks + foto; koordinat OCR tidak tersedia.
      await pumpSpeech(tester, hasImage: true, imageBytes: tinyPng);

      // Awalnya mode teks: tombol toggle menampilkan ikon gambar.
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);

      await tester.tap(find.byType(SpeechModeToggleButton));
      await tester.pump();

      // Mode foto memakai penampil biasa yang dapat di-zoom, bukan overlay OCR.
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.image_outlined), findsNothing);
    },
  );

  testWidgets(
    'tutup sheet tampilan via area kosong tetap di mode teks',
    (tester) async {
      await pumpSpeech(tester, hasImage: true, openTextView: true);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);

      await tester.tap(find.text('Aa'));
      await tester.pumpAndSettle();

      // Ketuk area kosong di luar sheet (barrier modal).
      await tester.tapAt(const Offset(400, 60));
      await tester.pumpAndSettle();

      expect(find.byType(SpeechScreen), findsOneWidget);
      expect(
        find.byIcon(Icons.image_outlined),
        findsOneWidget,
        reason: 'menutup sheet tidak boleh memindah ke mode gambar',
      );
    },
  );
}
