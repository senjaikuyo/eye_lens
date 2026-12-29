import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/speech/tts_service.dart';
import 'package:eye_lens/ui/settings/faq_screen.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const strings = AppStrings(isIndonesian: true);
  const channel = MethodChannel('flutter_tts');
  const readLabel = 'Bacakan';
  const stopLabel = 'Berhenti';

  late List<String> calls;

  setUp(() async {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'getVoices':
              return <Map<String, String>>[
                {
                  'name': 'id-id-x-dfz-local',
                  'locale': 'id-ID',
                  'network_required': 'false',
                },
              ];
            case 'isLanguageAvailable':
              return true;
            default:
              return 1;
          }
        });
    // TtsService adalah singleton: siapkan di luar zona waktu tiruan agar
    // inisialisasinya benar-benar selesai.
    await TtsService().refreshVoiceAvailability();
    await TtsService().setSpeed(1.0);
    calls.clear();
  });

  /// Suara berjalan lewat beberapa future lintas zona, jadi waktu nyata dan
  /// waktu tiruan dimajukan bergantian.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> openFaq(WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => LanguageProvider(),
        child: const MaterialApp(home: FaqScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> expandFirst(WidgetTester tester) async {
    await tester.tap(find.text(strings.faqItems.first['q']!));
    await tester.pumpAndSettle();
  }

  /// Meniru callback yang dikirim mesin suara Android ke Dart.
  Future<void> engineEvent(WidgetTester tester, String method) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
      (_) {},
    );
    await settle(tester);
  }

  testWidgets('menampilkan pertanyaan dan membuka jawaban', (tester) async {
    await openFaq(tester);

    expect(find.text(strings.faqItems.first['q']!), findsOneWidget);
    expect(find.text(strings.faqItems.first['a']!), findsNothing);

    await expandFirst(tester);

    expect(find.text(strings.faqItems.first['a']!), findsOneWidget);
    expect(find.text(readLabel), findsOneWidget);
  });

  testWidgets('Bacakan memulai suara dan Berhenti menghentikannya', (
    tester,
  ) async {
    await openFaq(tester);
    await expandFirst(tester);

    await tester.tap(find.text(readLabel));
    await settle(tester);

    expect(calls, contains('speak'));
    expect(find.text(stopLabel), findsOneWidget);

    calls.clear();
    await tester.tap(find.text(stopLabel));
    await settle(tester);

    expect(calls, contains('stop'));
    expect(find.text(readLabel), findsOneWidget);
  });

  testWidgets('menutup jawaban ikut menghentikan suara', (tester) async {
    await openFaq(tester);
    await expandFirst(tester);
    await tester.tap(find.text(readLabel));
    await settle(tester);

    calls.clear();
    await expandFirst(tester); // ketuk kedua menutup jawaban

    expect(calls, contains('stop'));
    await expandFirst(tester);
    expect(find.text(readLabel), findsOneWidget);
  });

  testWidgets('tombol kembali ke Bacakan setelah suara selesai', (
    tester,
  ) async {
    await openFaq(tester);
    await expandFirst(tester);
    await tester.tap(find.text(readLabel));
    await settle(tester);

    // Teks panjang dibacakan per potongan, jadi ulangi sampai habis.
    for (var i = 0; i < 20 && find.text(stopLabel).evaluate().isNotEmpty; i++) {
      await engineEvent(tester, 'speak.onStart');
      await engineEvent(tester, 'speak.onComplete');
    }

    expect(find.text(readLabel), findsOneWidget);
    expect(find.text(stopLabel), findsNothing);
  });
}
