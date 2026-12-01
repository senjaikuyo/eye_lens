import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/speech_back_navigation.dart';

void main() {
  group('resolveSpeechBackAction', () {
    test('mode teks pada layar bergambar kembali ke gambar dulu', () {
      expect(
        resolveSpeechBackAction(isTextView: true, hasImage: true),
        SpeechBackAction.switchToImage,
      );
    });

    test('mode gambar pada layar bergambar langsung menutup layar', () {
      expect(
        resolveSpeechBackAction(isTextView: false, hasImage: true),
        SpeechBackAction.popScreen,
      );
    });

    test('mode teks tanpa gambar tetap langsung menutup layar', () {
      // Kasus riwayat: layar hanya berisi teks, tidak ada mode gambar.
      expect(
        resolveSpeechBackAction(isTextView: true, hasImage: false),
        SpeechBackAction.popScreen,
      );
    });

    test('mode gambar tanpa gambar menutup layar', () {
      expect(
        resolveSpeechBackAction(isTextView: false, hasImage: false),
        SpeechBackAction.popScreen,
      );
    });
  });
}
