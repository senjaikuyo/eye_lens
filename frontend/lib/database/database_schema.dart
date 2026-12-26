part of 'database_helper.dart';

/// Definisi skema tabel, index, trigger retensi, dan migrasi v1–v5 untuk [DatabaseHelper].
extension _DatabaseSchemaExtension on DatabaseHelper {
  Future<void> _onCreate(Database db, int version) => _createSchema(db);

  Future<void> _createSchema(DatabaseExecutor db) async {
    await _createPengaturanTable(db);
    await _createRiwayatTable(db);
    await _createRiwayatRetentionTriggers(db);
  }

  Future<void> _createPengaturanTable(DatabaseExecutor db) async {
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
        is_synch INTEGER NOT NULL DEFAULT 0,
        mode_pembacaan TEXT NOT NULL DEFAULT 'otomatis'
      )
    ''');
  }

  Future<void> _createRiwayatTable(DatabaseExecutor db) async {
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
        updated_at TEXT NOT NULL,
        foto_path TEXT
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_riwayat_waktu
      ON tbl_riwayat (user_id, waktu DESC, id_riwayat DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_riwayat_sync
      ON tbl_riwayat (user_id, is_synch, waktu ASC)
    ''');
  }

  Future<void> _createRiwayatRetentionTriggers(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TRIGGER trg_limit_riwayat_50 AFTER INSERT ON tbl_riwayat
      BEGIN
        DELETE FROM tbl_riwayat
        WHERE user_id = NEW.user_id
          AND is_synch = 1
          AND id_riwayat NOT IN (
            SELECT id_riwayat FROM tbl_riwayat
            WHERE user_id = NEW.user_id AND is_synch = 1
            ORDER BY waktu DESC, id_riwayat DESC LIMIT 50
          );
      END;
    ''');
    await _createRiwayatUpdateTrigger(db);
  }

  Future<void> _createRiwayatUpdateTrigger(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_limit_riwayat_50_update
      AFTER UPDATE OF is_synch ON tbl_riwayat
      WHEN NEW.is_synch = 1
      BEGIN
        DELETE FROM tbl_riwayat
        WHERE user_id = NEW.user_id
          AND is_synch = 1
          AND id_riwayat NOT IN (
            SELECT id_riwayat FROM tbl_riwayat
            WHERE user_id = NEW.user_id AND is_synch = 1
            ORDER BY waktu DESC, id_riwayat DESC LIMIT 50
          );
      END;
    ''');
  }

  /// Migrasi bertahap v1 -> v2 -> v3 -> v4 -> v5 -> v6 -> v7.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    var version = oldVersion;
    if (version < 2) {
      await _upgradeFromV1(db);
      version = DatabaseHelper.schemaVersion;
    }
    if (version < 3) {
      await db.execute(
        'ALTER TABLE tbl_pengaturan '
        'ADD COLUMN tampilkan_warna_kursor INTEGER NOT NULL DEFAULT 1',
      );
      version = 3;
    }
    if (version < 4) {
      await db.execute(
        'ALTER TABLE tbl_pengaturan ADD COLUMN field_timestamps TEXT',
      );
      await _createRiwayatUpdateTrigger(db);
      version = 4;
    }
    if (version < 5) {
      await db.execute('ALTER TABLE tbl_riwayat ADD COLUMN foto_path TEXT');
    }
    if (version < 6) {
      await db.execute('''
        ALTER TABLE tbl_pengaturan
        ADD COLUMN mode_pembacaan TEXT NOT NULL DEFAULT 'otomatis'
      ''');
    }
    if (version < 7) {
      // Default mode OCR berubah ke Otomatis. Hanya baris baseline yang
      // belum pernah diubah pengguna yang ikut pindah; pilihan Offline
      // yang disengaja pengguna tetap dipertahankan.
      await db.execute(
        'UPDATE tbl_pengaturan SET mode_pembacaan = ? '
        'WHERE mode_pembacaan = ? AND terakhir_diperbarui <= ?',
        ['otomatis', 'offline', DatabaseHelper.baselineTimestamp],
      );
    }
  }

  Future<void> _upgradeFromV1(Database db) async {
    await db.transaction((txn) async {
      await txn.execute('DROP TRIGGER IF EXISTS trg_limit_riwayat_50');
      await txn.execute('DROP INDEX IF EXISTS idx_riwayat_waktu');
      await txn.execute('ALTER TABLE tbl_riwayat RENAME TO tbl_riwayat_v1');
      await txn.execute(
        'ALTER TABLE tbl_pengaturan RENAME TO tbl_pengaturan_v1',
      );

      await _createSchema(txn);
      await _migrateV1Rows(txn);

      await txn.execute('DROP TABLE tbl_riwayat_v1');
      await txn.execute('DROP TABLE tbl_pengaturan_v1');
    });
  }

  Future<void> _migrateV1Rows(Transaction txn) async {
    final now = DateTime.now().toIso8601String();
    final oldRiwayat = await txn.query('tbl_riwayat_v1');
    for (final row in oldRiwayat) {
      await txn.insert('tbl_riwayat', {
        'id_riwayat': row['id_riwayat'],
        'user_id': DatabaseHelper.legacyUserId,
        'client_uuid': DatabaseHelper.newClientUuid(),
        'judul': row['judul'] ?? '',
        'isi_teks': row['isi_teks'] ?? '',
        'jumlah_kata': row['jumlah_kata'] ?? 0,
        'sumber': row['sumber'] ?? 'kamera',
        'waktu': row['waktu'] ?? now,
        'is_synch': 0,
        'updated_at': row['waktu'] ?? now,
      });
    }

    final oldPengaturan = await txn.query(
      'tbl_pengaturan_v1',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );
    if (oldPengaturan.isEmpty) return;

    final row = oldPengaturan.first;
    await txn.insert('tbl_pengaturan', {
      'user_id': DatabaseHelper.legacyUserId,
      'tema': row['tema'] ?? 'sistem',
      'ukuran_teks': row['ukuran_teks'] ?? 18,
      'warna_kursor': row['warna_kursor'] ?? '#FACC15',
      'kontras': row['kontras'] ?? 'normal',
      'otomatis_putar': row['otomatis_putar'] ?? 1,
      'kecepatan_suara': row['kecepatan_suara'] ?? 1.0,
      'bahasa_suara': row['bahasa_suara'] ?? 'id-ID',
      'bahasa_aplikasi': row['bahasa_aplikasi'] ?? 'id',
      'terakhir_diperbarui': row['terakhir_diperbarui'] ?? now,
      'is_synch': 0,
    });
  }
}
