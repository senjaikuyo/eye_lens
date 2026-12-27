part of 'database_helper.dart';

/// Operasi DAO untuk tabel `tbl_riwayat` (selalu discoping oleh user aktif)
/// milik [DatabaseHelper].
extension DatabaseRiwayatDao on DatabaseHelper {
  Future<int> insertRiwayat({
    required String judul,
    required String isiTeks,
    required int jumlahKata,
    required String sumber,
    DateTime? waktu,
    String? clientUuid,
    String? fotoPath,
  }) async {
    final db = await database;
    final waktuStr = (waktu ?? DateTime.now()).toIso8601String();
    return db.insert('tbl_riwayat', {
      'user_id': _currentUserId,
      'client_uuid': clientUuid ?? DatabaseHelper.newClientUuid(),
      'judul': judul,
      'isi_teks': isiTeks,
      'jumlah_kata': jumlahKata,
      'sumber': sumber,
      'waktu': waktuStr,
      'is_synch': 0,
      'updated_at': DateTime.now().toIso8601String(),
      'foto_path': fotoPath,
    });
  }

  /// Nama file foto milik riwayat pengguna aktif, dipakai saat hapus semua.
  Future<List<String>> getRiwayatFotoPaths({int? userId}) async {
    final db = await database;
    final rows = await db.query(
      'tbl_riwayat',
      columns: ['foto_path'],
      where: 'user_id = ? AND foto_path IS NOT NULL',
      whereArgs: [_scope(userId)],
    );
    return rows
        .map((row) => row['foto_path'] as String?)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toList();
  }

  /// Seluruh nama file foto yang masih direferensikan riwayat pengguna mana pun.
  Future<Set<String>> getAllFotoPaths() async {
    final db = await database;
    final rows = await db.query(
      'tbl_riwayat',
      columns: ['foto_path'],
      where: 'foto_path IS NOT NULL',
    );
    return rows
        .map((row) => row['foto_path'] as String?)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toSet();
  }

  Future<List<Map<String, dynamic>>> getRiwayatList({int? limit = 50}) async {
    final db = await database;
    return db.query(
      'tbl_riwayat',
      where: 'user_id = ?',
      whereArgs: [_currentUserId],
      orderBy: 'waktu DESC, id_riwayat DESC',
      limit: limit,
    );
  }

  Future<Map<String, dynamic>?> getRiwayatById(int id) async {
    final db = await database;
    final res = await db.query(
      'tbl_riwayat',
      where: 'id_riwayat = ? AND user_id = ?',
      whereArgs: [id, _currentUserId],
      limit: 1,
    );
    return res.isNotEmpty ? res.first : null;
  }

  Future<int> deleteRiwayatById(int id) async {
    final db = await database;
    return db.delete(
      'tbl_riwayat',
      where: 'id_riwayat = ? AND user_id = ?',
      whereArgs: [id, _currentUserId],
    );
  }

  Future<int> clearAllRiwayat() async {
    final db = await database;
    return db.delete(
      'tbl_riwayat',
      where: 'user_id = ?',
      whereArgs: [_currentUserId],
    );
  }

  Future<int> getRiwayatCount() async {
    final db = await database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM tbl_riwayat WHERE user_id = ?', [
        _currentUserId,
      ]),
    );
    return count ?? 0;
  }

  Future<List<Map<String, dynamic>>> getUnsyncedRiwayat({
    int? userId,
    int? limit,
  }) async {
    final db = await database;
    return db.query(
      'tbl_riwayat',
      where: 'user_id = ? AND is_synch = ?',
      whereArgs: [_scope(userId), 0],
      orderBy: 'waktu ASC',
      limit: limit,
    );
  }

  Future<int> markRiwayatSynced(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    return db.rawUpdate(
      'UPDATE tbl_riwayat SET is_synch = 1 '
      'WHERE user_id = ? AND is_synch = 0 AND id_riwayat IN ($placeholders)',
      [_currentUserId, ...ids],
    );
  }

  /// Menandai riwayat tersinkron hanya bila `updated_at` masih sama saat dikirim.
  Future<int> confirmRiwayatSynced(
    List<Map<String, dynamic>> confirmations, {
    int? userId,
  }) async {
    if (confirmations.isEmpty) return 0;
    final db = await database;
    final scope = _scope(userId);
    return db.transaction((txn) async {
      var changed = 0;
      for (final item in confirmations) {
        changed += await txn.update(
          'tbl_riwayat',
          {'is_synch': 1},
          where:
              'user_id = ? AND client_uuid = ? AND updated_at = ? '
              'AND is_synch = 0',
          whereArgs: [scope, item['client_uuid'], item['updated_at']],
        );
      }
      return changed;
    });
  }

  Future<int> insertRiwayatModel(HistoryModel model) => insertRiwayat(
    judul: model.judul,
    isiTeks: model.isiTeks,
    jumlahKata: model.jumlahKata,
    sumber: model.sumber,
    waktu: model.waktuDateTime,
    clientUuid: model.clientUuid.isEmpty ? null : model.clientUuid,
    fotoPath: model.fotoPath,
  );

  /// Tanpa [limit], seluruh riwayat pengguna aktif dikembalikan.
  Future<List<HistoryModel>> getRiwayatModelList({int? limit}) async {
    final list = await getRiwayatList(limit: limit);
    return list.map(HistoryModel.fromMap).toList();
  }
}
