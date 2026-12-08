import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/logic/text_language_detector.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_tts');

  late List<String> setLanguageCalls;
  late List<String> callOrder;
  late List<double> setSpeechRateCalls;
  late List<String> speakCalls;
  late Map<String, bool> availableLanguages;
  late dynamic mockVoicesResponse;

  void installMockChannel() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'getVoices':
              return mockVoicesResponse;
            case 'isLanguageAvailable':
              final lang = call.arguments?.toString() ?? '';
              return availableLanguages[lang] ?? true;
            case 'setVoice':
              callOrder.add('setVoice');
              return 1;
            case 'setLanguage':
              callOrder.add('setLanguage:${call.arguments}');
              setLanguageCalls.add(call.arguments.toString());
              return 1;
            case 'setSpeechRate':
              setSpeechRateCalls.add((call.arguments as num).toDouble());
              return 1;
            case 'speak':
              speakCalls.add(call.arguments.toString());
              return 1;
            case 'stop':
            case 'pause':
            case 'setVolume':
            case 'setPitch':
              return 1;
            default:
              return 1;
          }
        });
  }

  setUp(() async {
    setLanguageCalls = [];
    callOrder = [];
    setSpeechRateCalls = [];
    speakCalls = [];
    availableLanguages = {'id-ID': true, 'en-US': true};
    mockVoicesResponse = <Map<String, String>>[
      {
        'name': 'id-id-x-dfz-local',
        'locale': 'id-ID',
        'network_required': 'false',
      },
      {
        'name': 'en-us-x-sfg-local',
        'locale': 'en-US',
        'network_required': 'false',
      },
    ];
    installMockChannel();

    final tts = TtsService();
    await tts.stop();
    tts.onProgress = null;
    tts.onStart = null;
    tts.onCompletion = null;
    tts.onPause = null;
    tts.onError = null;
    tts.onActiveLanguageChanged = null;
    tts.onMissingVoicePack = null;
    tts.setUiLanguage(TextLanguageDetector.indonesianCode);
    tts.setLanguageMode(TtsLanguageMode.auto);
    tts.resetDocumentLanguageContext(resetMissingNotifications: true);
    await tts.refreshVoiceAvailability(resetNotifications: true);
    await tts.setSpeed(1.5);
    setLanguageCalls.clear();
    callOrder.clear();
    setSpeechRateCalls.clear();
    speakCalls.clear();
  });

  test('auto mode memilih en-US untuk teks Inggris dan menjaga speed rate', () async {
    final tts = TtsService();
    final formatted = TextFormatter.formatRawText(
      'Store in a cool and dry place away from direct sunlight.',
    );

    await tts.speakFormattedResult(formatted);

    expect(setLanguageCalls, contains('en-US'));
    expect(tts.activeEngineLanguage, 'en-US');
    // Pastikan speechRate diterapkan ulang setelah pergantian bahasa.
    expect(setSpeechRateCalls, isNotEmpty);
    expect(setSpeechRateCalls.last, closeTo(0.75, 0.01));
    expect(speakCalls.length, 1);
  });

  test('fallback ke id-ID dan memanggil onMissingVoicePack sekali saat en-US tidak tersedia offline', () async {
    availableLanguages = {'id-ID': true, 'en-US': false};
    mockVoicesResponse = <Map<String, String>>[
      {
        'name': 'id-id-x-dfz-local',
        'locale': 'id-ID',
        'network_required': 'false',
      },
      {
        'name': 'en-us-x-sfg-network',
        'locale': 'en-US',
        'network_required': 'true',
      },
    ];

    final tts = TtsService();
    await tts.refreshVoiceAvailability(resetNotifications: true);
    expect(tts.isLanguageVoiceAvailable('id-ID'), isTrue);
    expect(tts.isLanguageVoiceAvailable('en-US'), isFalse);

    final missingEvents = <(String, String)>[];
    tts.onMissingVoicePack = (missing, fallback) {
      missingEvents.add((missing, fallback));
    };

    await tts.speak('Keep out of reach of children and store in a dry place.');
    await tts.speak('Please consult your doctor before taking this medicine.');

    expect(missingEvents.length, 1);
    expect(missingEvents.first, ('en-US', 'id-ID'));
    expect(tts.activeEngineLanguage, 'id-ID');
    expect(speakCalls.length, 2);
  });

  test('speakAlert tetap menggunakan bahasa UI walau dokumen berbahasa Inggris', () async {
    final tts = TtsService();
    await tts.speak('Keep out of reach of children.');
    expect(tts.activeEngineLanguage, 'en-US');

    setLanguageCalls.clear();
    await tts.speakAlert('Teks tidak ditemukan', languageCode: 'id-ID');

    expect(setLanguageCalls, contains('id-ID'));
    expect(tts.activeEngineLanguage, 'id-ID');
    expect(speakCalls.last, 'Teks tidak ditemukan');
  });

  test('aman bila getVoices mengembalikan int (kompatibel dengan mock test lama)', () async {
    mockVoicesResponse = 1;
    final tts = TtsService();

    await tts.refreshVoiceAvailability(resetNotifications: true);

    expect(tts.isLanguageVoiceAvailable('id-ID'), isTrue);
    expect(tts.isLanguageVoiceAvailable('en-US'), isTrue);
  });

  test('setLanguage dipanggil sebelum setVoice agar voice offline tidak ter-reset', () async {
    final tts = TtsService();
    await tts.speak('Store in a cool and dry place.');

    final langIdx = callOrder.indexOf('setLanguage:en-US');
    final voiceIdx = callOrder.indexOf('setVoice');
    expect(langIdx, isNonNegative);
    expect(voiceIdx, greaterThan(langIdx));
  });

  test('setUiLanguage saat dokumen aktif tidak menimpa konteks bahasa paragraf', () async {
    final tts = TtsService();
    const text = 'Keep out of reach of children.\nParacetamol 500mg';
    await tts.speak(text, startCharIndex: 0);
    expect(tts.activeEngineLanguage, 'en-US');

    // Simulasikan SpeechScreen.build() memanggil setUiLanguage('id-ID').
    tts.setUiLanguage('id-ID');

    // Seek ke baris ambigu "Paracetamol 500mg" harus tetap mewarisi en-US.
    final secondLineOffset = text.indexOf('Paracetamol');
    await tts.speak(text, startCharIndex: secondLineOffset);
    expect(tts.activeEngineLanguage, 'en-US');
  });

  test('teks multi-baris satu bahasa di jalur raw digabung mulus tanpa patah per baris', () async {
    final tts = TtsService();
    const multiLineId =
        'Simpan di tempat sejuk dan kering.\n'
        'Jauhkan dari jangkauan anak-anak.\n'
        'Baca aturan pakai sebelum digunakan.';
    await tts.speak(multiLineId);

    expect(tts.activeEngineLanguage, 'id-ID');
    expect(speakCalls.length, 1);
    expect(speakCalls.first, multiLineId);
  });
}
