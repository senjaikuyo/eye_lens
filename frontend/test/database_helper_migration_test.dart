import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:eye_lens/core/services/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
  });

  /// Membuat database versi 4 (tanpa kolom foto_path) di folder sementara.
  Future<void> createLegacyV4Database(Directory dir) async {
    await databaseFactoryFfi.setDatabasesPath(dir.path);
    final db = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, 'eyelens.db'),
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE tbl_pengaturan (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER NOT NULL UNIQUE,
              tema TEXT NOT NULL DEFAULT 'sistem',
              ukuran_teks INTEGER NOT NULL DEFAULT 18,
              warna_kursor TEXT NOT NULL DEFAULT '#FACC15',
              tampilkan_warna_kursor INTEGER NOT NULL DEFAULT 1,
              kontras TEXT NOT NULL DEFAULT 'normal',
              otomatis_putar INTEGER NOT NULL DEFAULT 1,
              kecepatan_suara REAL NOT NULL DEFAULT 1.0,
              bahasa_suara TEXT NOT NULL DEFAULT 'id-ID',
              bahasa_aplikasi TEXT NOT NULL DEFAULT 'id',
              terakhir_diperbarui TEXT NOT NULL,
              field_timestamps TEXT,
              is_synch INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE tbl_riwayat (
              id_riwayat INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id INTEGER NOT NULL,
              client_uuid TEXT NOT NULL UNIQUE,
              judul TEXT NOT NULL,
              isi_teks TEXT NOT NULL,
              jumlah_kata INTEGER NOT NULL,
              sumber TEXT NOT NULL,
              waktu TEXT NOT NULL,
              is_synch INTEGER NOT NULL DEFAULT 0,
              updated_at TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    await db.insert('tbl_riwayat', {
      'user_id': -1,
      'client_uuid': 'uuid-lama-1',
      'judul': 'Riwayat Lama',
      'isi_teks': 'Teks lama',
      'jumlah_kata': 2,
      'sumber': 'kamera',
      'waktu': '2026-01-01T10:00:00.000',
      'is_synch': 1,
      'updated_at': '2026-01-01T10:00:00.000',
    });
    await db.close();
  }

  test(
    'migrasi v4 ke v5 menambahkan foto_path dan mempertahankan data',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'eyelens_migrasi_v4',
      );
      addTearDown(() async {
        await DatabaseHelper.instance.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      await createLegacyV4Database(tempDir);

      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      final version = await db.getVersion();
      expect(version, DatabaseHelper.schemaVersion);

      final columns = await db.rawQuery('PRAGMA table_info(tbl_riwayat)');
      final columnNames = columns.map((row) => row['name']).toList();
      expect(columnNames, contains('foto_path'));

      final list = await dbHelper.getRiwayatModelList();
      expect(list.length, 1);
      expect(list.first.judul, 'Riwayat Lama');
      expect(list.first.fotoPath, isNull);
    },
  );

  /// Membuat database versi 1 (skema lama sebelum multi-user) di folder temp.
  Future<void> createLegacyV1Database(Directory dir) async {
    await databaseFactoryFfi.setDatabasesPath(dir.path);
    final db = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, 'eyelens.db'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE tbl_pengaturan (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              tema TEXT NOT NULL DEFAULT 'sistem',
              ukuran_teks INTEGER NOT NULL DEFAULT 18,
              warna_kursor TEXT NOT NULL DEFAULT '#FACC15',
              kontras TEXT NOT NULL DEFAULT 'normal',
              otomatis_putar INTEGER NOT NULL DEFAULT 1,
              kecepatan_suara REAL NOT NULL DEFAULT 1.0,
              bahasa_suara TEXT NOT NULL DEFAULT 'id-ID',
              bahasa_aplikasi TEXT NOT NULL DEFAULT 'id',
              terakhir_diperbarui TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE tbl_riwayat (
              id_riwayat INTEGER PRIMARY KEY AUTOINCREMENT,
              judul TEXT NOT NULL,
              isi_teks TEXT NOT NULL,
              jumlah_kata INTEGER NOT NULL,
              sumber TEXT NOT NULL,
              waktu TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE INDEX idx_riwayat_waktu ON tbl_riwayat (waktu DESC)
          ''');
          await db.execute('''
            CREATE TRIGGER trg_limit_riwayat_50 AFTER INSERT ON tbl_riwayat
            BEGIN
              SELECT 1;
            END
          ''');
        },
      ),
    );
    await db.insert('tbl_riwayat', {
      'judul': 'Riwayat V1',
      'isi_teks': 'Teks v1',
      'jumlah_kata': 2,
      'sumber': 'kamera',
      'waktu': '2025-12-01T08:00:00.000',
    });
    await db.insert('tbl_pengaturan', {
      'tema': 'gelap',
      'ukuran_teks': 20,
      'warna_kursor': '#FACC15',
      'kontras': 'tinggi',
      'otomatis_putar': 1,
      'kecepatan_suara': 1.0,
      'bahasa_suara': 'id-ID',
      'bahasa_aplikasi': 'id',
      'terakhir_diperbarui': '2025-12-01T08:00:00.000',
    });
    await db.close();
  }

  test('migrasi v1 ke v5 merekreasi skema terbaru tanpa kolom ganda', () async {
    final tempDir = await Directory.systemTemp.createTemp('eyelens_migrasi_v1');
    addTearDown(() async {
      await DatabaseHelper.instance.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    await createLegacyV1Database(tempDir);

    final dbHelper = DatabaseHelper.instance;
    final db = await dbHelper.database;
    expect(await db.getVersion(), DatabaseHelper.schemaVersion);

    final riwayatColumns = (await db.rawQuery('PRAGMA table_info(tbl_riwayat)'))
        .map((row) => row['name'])
        .toList();
    expect(riwayatColumns, contains('foto_path'));
    expect(riwayatColumns, contains('client_uuid'));
    expect(riwayatColumns, contains('is_synch'));

    final pengaturanColumns = (await db.rawQuery(
      'PRAGMA table_info(tbl_pengaturan)',
    )).map((row) => row['name']).toList();
    expect(pengaturanColumns, contains('tampilkan_warna_kursor'));
    expect(pengaturanColumns, contains('field_timestamps'));
    expect(pengaturanColumns, contains('is_synch'));

    final list = await dbHelper.getRiwayatModelList();
    expect(list.length, 1);
    expect(list.first.judul, 'Riwayat V1');
    expect(list.first.userId, DatabaseHelper.legacyUserId);
    expect(list.first.fotoPath, isNull);

    final pengaturan = await dbHelper.getPengaturan();
    expect(pengaturan['tema'], 'gelap');
    expect(pengaturan['ukuran_teks'], 20);

    // Kolom foto_path hasil rekreasi dapat langsung dipakai.
    await dbHelper.insertRiwayat(
      judul: 'Baru',
      isiTeks: 'Teks baru',
      jumlahKata: 2,
      sumber: 'galeri',
      fotoPath: 'uuid-baru.jpg',
    );
    final after = await dbHelper.getRiwayatModelList();
    expect(after.first.fotoPath, 'uuid-baru.jpg');
  });

  test(
    'database baru langsung memakai skema v5 dengan kolom foto_path',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('eyelens_baru_v5');
      addTearDown(() async {
        await DatabaseHelper.instance.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      await databaseFactoryFfi.setDatabasesPath(tempDir.path);

      final dbHelper = DatabaseHelper.instance;
      final db = await dbHelper.database;
      expect(await db.getVersion(), DatabaseHelper.schemaVersion);

      final columns = await db.rawQuery('PRAGMA table_info(tbl_riwayat)');
      expect(columns.map((row) => row['name']), contains('foto_path'));
    },
  );
}
