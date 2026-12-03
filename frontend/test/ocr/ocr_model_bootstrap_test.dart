import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:eye_lens/features/ocr/services/ocr_model_bootstrap.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this.files);

  final Map<String, Uint8List> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes == null) {
      throw FlutterError('Aset tidak ditemukan: $key');
    }
    return ByteData.sublistView(bytes);
  }
}

void main() {
  group('OcrModelBootstrap', () {
    late Directory target;

    setUp(() async {
      target = await Directory.systemTemp.createTemp('ocr_bootstrap_test_');
    });

    tearDown(() async {
      if (await target.exists()) {
        await target.delete(recursive: true);
      }
    });

    test('menyalin model bawaan dan menulis versi cache', () async {
      final bundle = _bundleWithSingleFile();

      await OcrModelBootstrap.installInto(target, assetBundle: bundle);

      final model = File(p.join(target.path, 'det.onnx'));
      expect(await model.readAsBytes(), <int>[1, 2, 3, 4]);
      expect(
        (await File(
          p.join(target.path, '.model_version'),
        ).readAsString()).trim(),
        'test-version',
      );
    });

    test('memperbaiki berkas yang hilang atau terpotong', () async {
      final bundle = _bundleWithSingleFile();
      await OcrModelBootstrap.installInto(target, assetBundle: bundle);

      final model = File(p.join(target.path, 'det.onnx'));
      await model.writeAsBytes(<int>[9]);

      await OcrModelBootstrap.installInto(target, assetBundle: bundle);

      expect(await model.readAsBytes(), <int>[1, 2, 3, 4]);
    });
  });
}

_FakeAssetBundle _bundleWithSingleFile() {
  final bytes = <int>[1, 2, 3, 4];
  final manifest = jsonEncode({
    'version': 'test-version',
    'files': [
      {'name': 'det.onnx', 'size': bytes.length, 'sha256': '0' * 64},
    ],
  });

  return _FakeAssetBundle({
    'assets/models/ppocrv5/manifest.json': Uint8List.fromList(
      utf8.encode(manifest),
    ),
    'assets/models/ppocrv5/det.onnx': Uint8List.fromList(bytes),
  });
}
