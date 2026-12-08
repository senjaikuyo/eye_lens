import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_cache.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_synthesizer.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('eyelens_tts_cache_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  SynthesizedAudioResult makeResult(String wavPath, {int durationMs = 2500}) {
    return SynthesizedAudioResult(
      filePath: wavPath,
      totalDuration: Duration(milliseconds: durationMs),
      sampleRate: 24000,
      segments: const [
        SynthesizedSegmentTiming(
          index: 0,
          charStart: 0,
          charEnd: 10,
          languageCode: 'id-ID',
          startMs: 0,
          endMs: 2500,
          speechStartMs: 100,
          speechEndMs: 2400,
        ),
      ],
      missingVoices: const {'en-US': 'id-ID'},
    );
  }

  group('TtsAudioCache', () {
    test('kunci cache deterministik dan peka terhadap teks & mode bahasa', () {
      final k1 = TtsAudioCache.computeKey(
        text: 'Halo dunia',
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: 'id-ID',
      );
      final k2 = TtsAudioCache.computeKey(
        text: 'Halo dunia',
        languageMode: TtsLanguageMode.auto,
        uiLanguageCode: 'id-ID',
      );
      final k3 = TtsAudioCache.computeKey(
        text: 'Halo dunia',
        languageMode: TtsLanguageMode.english,
        uiLanguageCode: 'id-ID',
      );

      expect(k1, k2);
      expect(k1, isNot(k3));
    });

    test('menyimpan dan membaca kembali WAV beserta manifest segmen', () async {
      final cache = TtsAudioCache(directoryProvider: () async => tempDir);
      final key = TtsAudioCache.computeKey(
        text: 'Halo dunia',
        languageMode: TtsLanguageMode.indonesian,
        uiLanguageCode: 'id-ID',
      );
      final wavPath = await cache.wavPathForKey(key);
      await File(wavPath).writeAsBytes(List<int>.filled(512, 1));

      await cache.put(key, makeResult(wavPath, durationMs: 3200));

      final hit = await cache.get(key);
      expect(hit, isNotNull);
      expect(hit!.filePath, wavPath);
      expect(hit.totalDuration, const Duration(milliseconds: 3200));
      expect(hit.segments.length, 1);
      expect(hit.missingVoices, {'en-US': 'id-ID'});
    });

    test('mengembalikan null dan membersihkan berkas WAV kosong (<= 44 byte)', () async {
      final cache = TtsAudioCache(directoryProvider: () async => tempDir);
      final key = 'corrupt_key';
      final wavPath = await cache.wavPathForKey(key);
      await File(wavPath).writeAsBytes(List<int>.filled(44, 0));
      await cache.put(key, makeResult(wavPath));

      final hit = await cache.get(key);
      expect(hit, isNull);
      expect(await File(wavPath).exists(), isFalse);
    });

    test('eviksi LRU menghapus entri terlama saat melebihi batas maxBytes', () async {
      final cache = TtsAudioCache(
        directoryProvider: () async => tempDir,
        maxBytes: 1500,
      );

      final path1 = await cache.wavPathForKey('old_entry');
      await File(path1).writeAsBytes(List<int>.filled(900, 1));
      await cache.put('old_entry', makeResult(path1));
      // Pastikan timestamp entri pertama lebih lama
      final oldMeta = File('${tempDir.path}/old_entry.meta.json');
      await oldMeta.setLastModified(
        DateTime.now().subtract(const Duration(minutes: 5)),
      );

      final path2 = await cache.wavPathForKey('new_entry');
      await File(path2).writeAsBytes(List<int>.filled(900, 2));
      await cache.put('new_entry', makeResult(path2));

      expect(await cache.get('old_entry'), isNull);
      expect(await cache.get('new_entry'), isNotNull);
    });
  });
}
