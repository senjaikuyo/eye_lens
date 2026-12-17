import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/services/history/riwayat_photo_store.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('eyelens_photo_store');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  RiwayatPhotoStore buildStore({RiwayatPhotoCompressor? compressor}) {
    return RiwayatPhotoStore(
      documentsDirProvider: () async => tempDir,
      compressor: compressor ?? (bytes) async => bytes,
    );
  }

  test(
    'savePhoto menyimpan file .jpg dan readBytes mengembalikannya',
    () async {
      final store = buildStore();
      final bytes = Uint8List.fromList([1, 2, 3, 4]);

      final name = await store.savePhoto(bytes, clientUuid: 'uuid-1');

      expect(name, 'uuid-1.jpg');
      final file = await store.fileFor(name);
      expect(file, isNotNull);
      expect(await file!.readAsBytes(), bytes);
      expect(await store.readBytes(name), bytes);
    },
  );

  test('savePhoto mengembalikan null saat kompresor gagal', () async {
    final store = buildStore(
      compressor: (_) async => throw StateError('kompresi gagal'),
    );

    final name = await store.savePhoto(
      Uint8List.fromList([1]),
      clientUuid: 'gagal',
    );

    expect(name, isNull);
  });

  test('savePhoto memakai hasil kompresor', () async {
    final store = buildStore(
      compressor: (bytes) async => Uint8List.fromList([9, 9]),
    );

    final name = await store.savePhoto(
      Uint8List.fromList([1, 2, 3]),
      clientUuid: 'kompres',
    );

    expect(await store.readBytes(name), [9, 9]);
  });

  test('normalizeFileName menolak path traversal dan ekstensi lain', () {
    expect(RiwayatPhotoStore.normalizeFileName(null), isNull);
    expect(RiwayatPhotoStore.normalizeFileName(''), isNull);
    expect(RiwayatPhotoStore.normalizeFileName('../evil.jpg'), isNull);
    expect(RiwayatPhotoStore.normalizeFileName('sub/a.jpg'), isNull);
    expect(RiwayatPhotoStore.normalizeFileName('a.png'), isNull);
    expect(RiwayatPhotoStore.normalizeFileName('a.jpg'), 'a.jpg');
  });

  test('fileFor dan readBytes mengembalikan null untuk file hilang', () async {
    final store = buildStore();

    expect(await store.fileFor('tidak-ada.jpg'), isNull);
    expect(await store.readBytes('tidak-ada.jpg'), isNull);
  });

  test('deletePhoto menghapus file foto', () async {
    final store = buildStore();
    final name = await store.savePhoto(
      Uint8List.fromList([1]),
      clientUuid: 'hapus',
    );
    expect(await store.fileFor(name), isNotNull);

    await store.deletePhoto(name);

    expect(await store.fileFor(name), isNull);
  });

  test('purgeOrphans hanya menghapus file yang tidak direferensikan', () async {
    final store = buildStore();
    final keep = await store.savePhoto(
      Uint8List.fromList([1]),
      clientUuid: 'keep',
    );
    final orphan = await store.savePhoto(
      Uint8List.fromList([2]),
      clientUuid: 'orphan',
    );
    final dir = Directory('${tempDir.path}/${RiwayatPhotoStore.folderName}');
    final stray = File('${dir.path}/stray.txt');
    await stray.writeAsString('x');

    final deleted = await store.purgeOrphans({keep!});

    expect(deleted, 2);
    expect(await store.fileFor(keep), isNotNull);
    expect(await store.fileFor(orphan), isNull);
    expect(await stray.exists(), isFalse);
  });
}
