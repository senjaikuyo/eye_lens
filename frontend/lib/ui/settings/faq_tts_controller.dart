import 'package:flutter/foundation.dart';

import 'package:eye_lens/services/speech/tts_service.dart';

/// Status pembacaan suara pada halaman FAQ.
enum FaqSpeechStatus { idle, speaking }

/// Controller pembacaan suara (TTS) untuk item FAQ.
///
/// Dipakai oleh: [FaqScreen]. Terhubung ke: [TtsService].
class FaqTtsController extends ChangeNotifier {
  final TtsService _tts;
  FaqSpeechStatus _status = FaqSpeechStatus.idle;
  int? _playingIndex;
  bool _disposed = false;

  FaqTtsController({TtsService? ttsService}) : _tts = ttsService ?? TtsService() {
    _tts.onCompletion = _handleDone;
    _tts.onError = (_) => _handleDone();
  }

  FaqSpeechStatus get status => _status;
  int? get playingIndex => _playingIndex;
  bool isSpeakingAt(int index) =>
      _status == FaqSpeechStatus.speaking && _playingIndex == index;

  Future<void> toggleSpeak({
    required int index,
    required String text,
    required bool isIndonesian,
  }) async {
    if (isSpeakingAt(index)) {
      await stop();
      return;
    }
    _tts.setUiLanguage(isIndonesian ? 'id' : 'en');
    _tts.setLanguageMode(
      isIndonesian ? TtsLanguageMode.indonesian : TtsLanguageMode.english,
    );
    _playingIndex = index;
    _status = FaqSpeechStatus.speaking;
    _notify();
    await _tts.speak(text);
  }

  Future<void> stopIfPlaying(int index) async {
    if (!isSpeakingAt(index)) return;
    await stop();
  }

  Future<void> stop() async {
    await _tts.stop();
    _playingIndex = null;
    _status = FaqSpeechStatus.idle;
    _notify();
  }

  void _handleDone() {
    if (_disposed) return;
    _playingIndex = null;
    _status = FaqSpeechStatus.idle;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tts.onCompletion = null;
    _tts.onError = null;
    _tts.setLanguageMode(TtsLanguageMode.auto);
    _tts.stop();
    super.dispose();
  }
}
