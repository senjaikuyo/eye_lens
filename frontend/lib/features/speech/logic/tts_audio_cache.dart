import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';
import 'package:eye_lens/features/speech/logic/tts_audio_synthesizer.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';

/// Cache disk LRU ringan untuk menyimpan hasil sintesis WAV + manifest segmen.
///
/// Memungkinkan putar ulang dokumen yang sama (atau buka ulang dari Riwayat)
/// secara instan (0 ms) tanpa sintesis ulang, dengan batas kapasitas 30 MB.
class TtsAudioCache {
  static const int defaultMaxBytes = 30 * 1024 * 1024; // 30 MB (~10 menit audio)
  static const String _cacheFolderName = 'eyelens_tts_audio_cache';
  static const String _schemaVersion = 'v1';

  final Future<Directory> Function() _directoryProvider;
  final int maxBytes;

  TtsAudioCache({
    Future<Directory> Function()? directoryProvider,
    this.maxBytes = defaultMaxBytes,
  }) : _directoryProvider = directoryProvider ?? _defaultCacheDir;

  static Future<Directory> _defaultCacheDir() async {
    final tempDir = await getTemporaryDirectory();
    final cacheDir = Directory(p.join(tempDir.path, _cacheFolderName));
    if (!await cacheDir.exists()) {
      await cacheDir.create(recursive: true);
    }
    return cacheDir;
  }

  /// Menghitung kunci deterministik berbasis teks dan mode bahasa.
  /// Kecepatan pemutaran sengaja TIDAK masuk kunci karena 1 WAV kanonikal 1.0x
  /// melayani semua kecepatan (1x / 1.25x / 1.5x / 2x) via ExoPlayer.
  static String computeKey({
    required String text,
    required TtsLanguageMode languageMode,
    required String uiLanguageCode,
    String voiceGeneration = '0',
  }) {
    final input =
        '$_schemaVersion|${languageMode.name}|${uiLanguageCode.toLowerCase()}|$voiceGeneration|${text.length}|$text';
    final h1 = _fnv1a32(input, 0x811c9dc5);
    final h2 = _fnv1a32(input, 0x27d4eb2d, step: 2, start: 0);
    final h3 = _fnv1a32(input, 0x165667b1, step: 2, start: 1);
    final h4 = _fnv1a32Reverse(input, 0x9e3779b1);
    final hex = [h1, h2, h3, h4]
        .map((v) => v.toRadixString(16).padLeft(8, '0'))
        .join();
    return 'tts_${text.length}_$hex';
  }

  static int _fnv1a32(
    String input,
    int seed, {
    int step = 1,
    int start = 0,
  }) {
    var hash = seed & 0xFFFFFFFF;
    const prime = 0x01000193;
    final units = input.codeUnits;
    for (var i = start; i < units.length; i += step) {
      hash ^= units[i] & 0xFFFF;
      hash = (hash * prime) & 0xFFFFFFFF;
    }
    return hash;
  }

  static int _fnv1a32Reverse(String input, int seed) {
    var hash = seed & 0xFFFFFFFF;
    const prime = 0x01000193;
    final units = input.codeUnits;
    for (var i = units.length - 1; i >= 0; i--) {
      hash ^= units[i] & 0xFFFF;
      hash = (hash * prime) & 0xFFFFFFFF;
    }
    return hash;
  }

  Future<String> wavPathForKey(String key) async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return p.join(dir.path, '$key.wav');
  }

  Future<File> _metaFileForKey(String key) async {
    final dir = await _directoryProvider();
    return File(p.join(dir.path, '$key.meta.json'));
  }

  /// Membaca hasil sintesis dari cache bila WAV dan manifest masih lengkap & valid.
  Future<SynthesizedAudioResult?> get(String key) async {
    try {
      final wavPath = await wavPathForKey(key);
      final wavFile = File(wavPath);
      final metaFile = await _metaFileForKey(key);
      if (!await wavFile.exists() || !await metaFile.exists()) return null;

      final wavStat = await wavFile.stat();
      if (wavStat.size <= 44) {
        await _deleteEntry(wavFile, metaFile);
        return null;
      }

      final raw = await metaFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await _deleteEntry(wavFile, metaFile);
        return null;
      }

      if (decoded['schema'] != _schemaVersion) {
        await _deleteEntry(wavFile, metaFile);
        return null;
      }

      final totalDurationMs = (decoded['totalDurationMs'] as num?)?.toInt() ?? 0;
      final sampleRate = (decoded['sampleRate'] as num?)?.toInt() ?? 24000;
      final rawSegments = decoded['segments'];
      if (totalDurationMs <= 0 || rawSegments is! List || rawSegments.isEmpty) {
        await _deleteEntry(wavFile, metaFile);
        return null;
      }

      final segments = <SynthesizedSegmentTiming>[
        for (final item in rawSegments)
          if (item is Map) SynthesizedSegmentTiming.fromMap(item),
      ];
      if (segments.isEmpty) {
        await _deleteEntry(wavFile, metaFile);
        return null;
      }

      final missingVoices = <String, String>{};
      final rawMissing = decoded['missingVoices'];
      if (rawMissing is Map) {
        for (final entry in rawMissing.entries) {
          if (entry.key is String && entry.value is String) {
            missingVoices[entry.key as String] = entry.value as String;
          }
        }
      }

      // Perbarui timestamp agar entri ini dianggap baru diakses (LRU)
      final now = DateTime.now();
      try {
        await metaFile.setLastModified(now);
      } catch (_) {}

      return SynthesizedAudioResult(
        filePath: wavPath,
        totalDuration: Duration(milliseconds: totalDurationMs),
        sampleRate: sampleRate,
        segments: segments,
        missingVoices: missingVoices,
      );
    } catch (_) {
      return null;
    }
  }

  /// Menyimpan manifest metadata untuk WAV yang baru selesai disintesis dan
  /// membersihkan entri terlama bila kapasitas melampaui [maxBytes].
  Future<void> put(String key, SynthesizedAudioResult result) async {
    try {
      final metaFile = await _metaFileForKey(key);
      await metaFile.parent.create(recursive: true);

      final payload = <String, Object>{
        'schema': _schemaVersion,
        'totalDurationMs': result.totalDuration.inMilliseconds,
        'sampleRate': result.sampleRate,
        'missingVoices': result.missingVoices,
        'segments': [for (final s in result.segments) s.toJson()],
      };
      await metaFile.writeAsString(jsonEncode(payload), flush: true);
      await _evictIfNeeded(protectedKey: key);
    } catch (_) {
      // Kegagalan menulis metadata cache tidak boleh menghentikan pemutaran.
    }
  }

  /// Menghapus seluruh cache audio (mis. sesudah pengguna mengunduh paket suara baru).
  Future<void> clear() async {
    try {
      final dir = await _directoryProvider();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        try {
          if (entity is File) {
            await entity.delete();
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _evictIfNeeded({String? protectedKey}) async {
    final dir = await _directoryProvider();
    if (!await dir.exists()) return;

    final entries = <_CacheEntry>[];
    var totalSize = 0;

    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.wav')) continue;
      final base = p.basenameWithoutExtension(entity.path);
      final metaFile = File(p.join(dir.path, '$base.meta.json'));
      final wavStat = await entity.stat();
      final metaStat = await metaFile.exists() ? await metaFile.stat() : null;
      final size = wavStat.size + (metaStat?.size ?? 0);
      final lastUsed = metaStat?.modified ?? wavStat.modified;
      totalSize += size;
      entries.add(
        _CacheEntry(
          key: base,
          wavFile: entity,
          metaFile: metaFile,
          sizeBytes: size,
          lastUsed: lastUsed,
        ),
      );
    }

    if (totalSize <= maxBytes) return;

    // Urutkan dari yang paling lama tidak dipakai (LRU)
    entries.sort((a, b) => a.lastUsed.compareTo(b.lastUsed));

    for (final entry in entries) {
      if (totalSize <= maxBytes) break;
      if (entry.key == protectedKey) continue;
      await _deleteEntry(entry.wavFile, entry.metaFile);
      totalSize -= entry.sizeBytes;
    }
  }

  Future<void> _deleteEntry(File wavFile, File metaFile) async {
    try {
      if (await wavFile.exists()) await wavFile.delete();
    } catch (_) {}
    try {
      if (await metaFile.exists()) await metaFile.delete();
    } catch (_) {}
  }
}

class _CacheEntry {
  final String key;
  final File wavFile;
  final File metaFile;
  final int sizeBytes;
  final DateTime lastUsed;

  const _CacheEntry({
    required this.key,
    required this.wavFile,
    required this.metaFile,
    required this.sizeBytes,
    required this.lastUsed,
  });
}
