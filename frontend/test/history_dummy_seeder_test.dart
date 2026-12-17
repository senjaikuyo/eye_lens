import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:eye_lens/core/services/database_helper.dart';
import 'package:eye_lens/features/history/logic/history_dummy_seeder.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    final tempDir = await Directory.systemTemp.createTemp(
      'eyelens_dummy_seed_test',
    );
    await databaseFactoryFfi.setDatabasesPath(tempDir.path);
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final dbHelper = DatabaseHelper.instance;
    await dbHelper.setCurrentUserId(42);
    final db = await dbHelper.database;
    await db.delete('tbl_riwayat');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  test('seed membuat data dummy dengan status sinkron campuran', () async {
    final inserted = await HistoryDummySeeder.seed(
      now: DateTime(2026, 12, 14, 12, 0),
    );

    expect(inserted, HistoryDummySeeder.sampleCount);

    final rows = await DatabaseHelper.instance.getRiwayatList(limit: 100);
    expect(rows.length, HistoryDummySeeder.sampleCount);
    expect(rows.where((row) => row['is_synch'] == 1).length, 6);
    expect(rows.where((row) => row['is_synch'] == 0).length, 6);
    expect(rows.map((row) => row['sumber']).toSet(), {'kamera', 'galeri'});
    expect(
      rows.every(
        (row) => (row['client_uuid'] as String).startsWith(
          HistoryDummySeeder.uuidPrefix,
        ),
      ),
      isTrue,
    );
  });

  test('seed ulang mengganti data dummy tanpa menggandakannya', () async {
    await HistoryDummySeeder.seed(now: DateTime(2026, 12, 14, 12, 0));
    await HistoryDummySeeder.seed(now: DateTime(2026, 12, 14, 13, 0));

    expect(
      await DatabaseHelper.instance.getRiwayatCount(),
      HistoryDummySeeder.sampleCount,
    );
  });

  test('seed aman dipakai bergantian oleh beberapa pengguna', () async {
    final dbHelper = DatabaseHelper.instance;
    await HistoryDummySeeder.seed(now: DateTime(2026, 12, 14, 12, 0));

    await dbHelper.setCurrentUserId(43);
    expect(
      await HistoryDummySeeder.seed(now: DateTime(2026, 12, 14, 13, 0)),
      HistoryDummySeeder.sampleCount,
    );
    expect(
      (await dbHelper.getRiwayatList(limit: 100)).length,
      HistoryDummySeeder.sampleCount,
    );

    await dbHelper.setCurrentUserId(42);
    expect(
      (await dbHelper.getRiwayatList(limit: 100)).length,
      HistoryDummySeeder.sampleCount,
    );

    await dbHelper.setCurrentUserId(43);
    expect(
      (await dbHelper.getRiwayatList(limit: 100)).length,
      HistoryDummySeeder.sampleCount,
    );
  });

  test(
    'data dummy mencakup rentang hari ini sampai lebih dari 30 hari',
    () async {
      final now = DateTime(2026, 12, 14, 12, 0);
      await HistoryDummySeeder.seed(now: now);

      final rows = await DatabaseHelper.instance.getRiwayatList(limit: 100);
      final dates = rows.map((row) => DateTime.parse(row['waktu'] as String));
      final today = DateTime(now.year, now.month, now.day);

      expect(
        dates.any(
          (date) =>
              date.year == today.year &&
              date.month == today.month &&
              date.day == today.day,
        ),
        isTrue,
      );
      expect(
        dates.any(
          (date) => date.isBefore(today.subtract(const Duration(days: 30))),
        ),
        isTrue,
      );
    },
  );
}
