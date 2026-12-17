import 'package:flutter_tts/flutter_tts.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/speech/text_language_detector.dart';
import 'package:eye_lens/services/speech/tts_service.dart';

/// Pengelola bahasa, paket suara offline, dan konteks deteksi bahasa untuk [TtsService].
///
/// Alur Baca Suara (TTS):
/// 1. [TtsService] menerima perintah baca dari [DocumentAudioPlayer] / UI.
/// 2. [TtsVoiceManager] mengecek ketersediaan suara offline (`id-ID` / `en-US`),
///    menerapkan urutan `setLanguage` -> `setVoice` -> `setSpeechRate`, dan
///    menangani notifikasi paket suara yang hilang maksimal 1x per sesi.
class TtsVoiceManager {
  final FlutterTts _flutterTts;

  TtsLanguageMode languageMode = TtsLanguageMode.auto;
  String uiLanguageCode = TextLanguageDetector.indonesianCode;
  String? activeEngineLanguage;
  String lastDetectedLanguage = TextLanguageDetector.indonesianCode;

  final Map<String, bool> _voiceAvailability = {
    TextLanguageDetector.indonesianCode: true,
    TextLanguageDetector.englishCode: true,
  };
  final Map<String, Map<String, String>> _offlineVoices = {};
  bool _voiceAvailabilityLoaded = false;
  final Set<String> _notifiedMissingLanguages = {};

  TtsVoiceManager(this._flutterTts);

  String get currentActiveLanguage => activeEngineLanguage ?? uiLanguageCode;

  bool isLanguageVoiceAvailable(String languageCode) {
    return _voiceAvailability[languageCode] ?? true;
  }

  void markLanguageUnavailable(String languageCode) {
    _voiceAvailability[languageCode] = false;
  }

  void setLanguageMode(TtsLanguageMode mode) {
    languageMode = mode;
    if (mode == TtsLanguageMode.indonesian) {
      lastDetectedLanguage = TextLanguageDetector.indonesianCode;
    } else if (mode == TtsLanguageMode.english) {
      lastDetectedLanguage = TextLanguageDetector.englishCode;
    }
  }

  void setUiLanguage(String languageCode, {required bool canResetDetected}) {
    final normalized = normalizeSupportedCode(languageCode);
    if (uiLanguageCode == normalized) return;
    uiLanguageCode = normalized;
    if (languageMode == TtsLanguageMode.auto && canResetDetected) {
      lastDetectedLanguage = uiLanguageCode;
    }
  }

  void resetDocumentLanguageContext({bool resetMissingNotifications = false}) {
    lastDetectedLanguage = preferredFallbackLanguage();
    if (resetMissingNotifications) {
      _notifiedMissingLanguages.clear();
    }
  }

  String preferredFallbackLanguage() {
    return switch (languageMode) {
      TtsLanguageMode.indonesian => TextLanguageDetector.indonesianCode,
      TtsLanguageMode.english => TextLanguageDetector.englishCode,
      TtsLanguageMode.auto => uiLanguageCode,
    };
  }

  static String normalizeSupportedCode(String code) {
    return code.toLowerCase().startsWith('en')
        ? TextLanguageDetector.englishCode
        : TextLanguageDetector.indonesianCode;
  }

  static String alternateLanguage(String code) {
    return code == TextLanguageDetector.englishCode
        ? TextLanguageDetector.indonesianCode
        : TextLanguageDetector.englishCode;
  }

  void notifyMissingVoiceOnce(
    String missingLanguageCode,
    String fallbackLanguageCode,
    void Function(String, String)? onMissingVoicePack,
  ) {
    if (_notifiedMissingLanguages.add(missingLanguageCode)) {
      onMissingVoicePack?.call(missingLanguageCode, fallbackLanguageCode);
    }
  }

  /// Memperbarui cache ketersediaan paket suara offline (`id-ID` & `en-US`).
  Future<void> refreshVoiceAvailability({
    bool resetNotifications = false,
  }) async {
    if (resetNotifications) {
      _notifiedMissingLanguages.clear();
    }

    _offlineVoices.clear();
    final foundOfflineByVoices = <String, bool>{};
    var parsedVoicesList = false;

    try {
      final dynamic rawVoices = await _flutterTts.getVoices;
      if (rawVoices is List && rawVoices.isNotEmpty) {
        parsedVoicesList = _parseOfflineVoices(rawVoices, foundOfflineByVoices);
      }
    } catch (_) {
      // Abaikan bila platform/mock tidak mendukung getVoices.
    }

    for (final langCode in const [
      TextLanguageDetector.indonesianCode,
      TextLanguageDetector.englishCode,
    ]) {
      if (parsedVoicesList && foundOfflineByVoices.containsKey(langCode)) {
        _voiceAvailability[langCode] = foundOfflineByVoices[langCode]!;
        continue;
      }
      _voiceAvailability[langCode] = await _queryLanguageAvailable(langCode);
    }

    _voiceAvailabilityLoaded = true;
  }

  bool _parseOfflineVoices(
    List<dynamic> rawVoices,
    Map<String, bool> foundOfflineByVoices,
  ) {
    var parsedAny = false;
    for (final item in rawVoices) {
      if (item is! Map) continue;
      final rawLocale = item['locale']?.toString() ?? '';
      final normalizedLocale = rawLocale.replaceAll('_', '-').toLowerCase();
      final targetCode = _targetCodeForLocale(normalizedLocale);
      if (targetCode == null) continue;

      parsedAny = true;
      final networkRaw =
          item['network_required']?.toString().toLowerCase() ?? '';
      final isNetworkRequired = networkRaw == 'true' || networkRaw == '1';

      if (isNetworkRequired) {
        foundOfflineByVoices.putIfAbsent(targetCode, () => false);
        continue;
      }

      foundOfflineByVoices[targetCode] = true;
      final isExactMatch = normalizedLocale == targetCode.toLowerCase();
      if (!_offlineVoices.containsKey(targetCode) || isExactMatch) {
        final name = item['name']?.toString();
        if (name != null && name.isNotEmpty && rawLocale.isNotEmpty) {
          _offlineVoices[targetCode] = {'name': name, 'locale': rawLocale};
        }
      }
    }
    return parsedAny;
  }

  String? _targetCodeForLocale(String normalizedLocale) {
    if (normalizedLocale == 'id-id' || normalizedLocale.startsWith('id-')) {
      return TextLanguageDetector.indonesianCode;
    }
    if (normalizedLocale == 'en-us' || normalizedLocale.startsWith('en-')) {
      return TextLanguageDetector.englishCode;
    }
    return null;
  }

  Future<bool> _queryLanguageAvailable(String langCode) async {
    try {
      final dynamic available = await _flutterTts.isLanguageAvailable(langCode);
      if (available is bool) return available;
      if (available is num) return available == 1;
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<void> ensureVoicesLoaded() async {
    if (!_voiceAvailabilityLoaded) {
      await refreshVoiceAvailability();
    }
  }

  /// Terapkan bahasa + voice offline + speed rate ke engine (urutan dijaga agar
  /// `setLanguage` tidak me-reset voice offline dan rate).
  Future<void> applyNativeLanguageAndRate(
    String languageCode, {
    required double speedMultiplier,
  }) async {
    await _flutterTts.setLanguage(languageCode);
    final offlineVoice = _offlineVoices[languageCode];
    if (offlineVoice != null) {
      try {
        await _flutterTts.setVoice(offlineVoice);
      } catch (_) {
        // Lanjut dengan setLanguage standar bila setVoice tidak didukung.
      }
    }
    final nativeRate = (0.5 * speedMultiplier).clamp(0.1, 1.0);
    await _flutterTts.setSpeechRate(nativeRate);
  }

  /// Menentukan konteks bahasa paragraf sebelum [paragraphIndex].
  String resolveContextLanguageBeforeParagraph(
    FormattedTextResult result,
    int paragraphIndex,
  ) {
    if (languageMode != TtsLanguageMode.auto) {
      return preferredFallbackLanguage();
    }
    var contextLang =
        TextLanguageDetector.detect(result.fullText).languageCode ??
        uiLanguageCode;
    final limit = paragraphIndex.clamp(0, result.paragraphs.length);
    for (var i = 0; i < limit; i++) {
      final detected = TextLanguageDetector.detect(result.paragraphs[i].text);
      if (detected.languageCode != null) {
        contextLang = detected.languageCode!;
      }
    }
    return contextLang;
  }

  /// Menentukan konteks bahasa dari prefix teks mentah sebelum [startIndex].
  String resolveContextLanguageForRawPrefix(String text, int startIndex) {
    if (languageMode != TtsLanguageMode.auto) {
      return preferredFallbackLanguage();
    }
    var contextLang =
        TextLanguageDetector.detect(text).languageCode ?? uiLanguageCode;
    if (startIndex <= 0) return contextLang;

    final prefix = text.substring(0, startIndex.clamp(0, text.length));
    for (final line in prefix.split('\n')) {
      final detected = TextLanguageDetector.detect(line);
      if (detected.languageCode != null) {
        contextLang = detected.languageCode!;
      }
    }
    return contextLang;
  }
}
