part of 'database_helper.dart';

/// Operasi DAO untuk tabel `tbl_pengaturan`, baseline, migrasi legacy, dan
/// rekonsiliasi konflik per-field milik [DatabaseHelper].
extension DatabasePengaturanDao on DatabaseHelper {
  /// True bila baris hanya berisi nilai bawaan (belum pernah diubah pengguna).
  bool isBaselinePengaturan(Map<String, dynamic> row) {
    return (row['tema'] == 'light' || row['tema'] == 'sistem') &&
        row['ukuran_teks'] == 18 &&
        row['warna_kursor'] == '#FACC15' &&
        ((row['tampilkan_warna_kursor'] as num?)?.toInt() ?? 1) == 1 &&
        row['kontras'] == 'normal' &&
        ((row['otomatis_putar'] as num?)?.toInt() ?? 1) == 1 &&
        ((row['kecepatan_suara'] as num?)?.toDouble() ?? 1.0) == 1.0 &&
        row['bahasa_suara'] == 'id-ID' &&
        row['bahasa_aplikasi'] == 'id' &&
        row['mode_pembacaan'] == 'offline';
  }

  /// True bila baris masih pada timestamp epoch baseline dan belum pernah diedit.
  bool isUntouchedPengaturan(Map<String, dynamic> row) {
    final parsed = DateTime.tryParse(
      row['terakhir_diperbarui'] as String? ?? '',
    );
    final baseline = DateTime.tryParse(DatabaseHelper.baselineTimestamp);
    final atBaseline =
        parsed != null && baseline != null && !parsed.isAfter(baseline);
    return atBaseline && isBaselinePengaturan(row);
  }

  Map<String, dynamic> _defaultPengaturanRow(int scope) => {
    'user_id': scope,
    'tema': 'light',
    'ukuran_teks': 18,
    'warna_kursor': '#FACC15',
    'tampilkan_warna_kursor': 1,
    'kontras': 'normal',
    'otomatis_putar': 1,
    'kecepatan_suara': 1.0,
    'bahasa_suara': 'id-ID',
    'bahasa_aplikasi': 'id',
    'terakhir_diperbarui': DatabaseHelper.baselineTimestamp,
    'field_timestamps': DatabaseHelper.baselineFieldTimestamps,
    'is_synch': 1,
    'mode_pembacaan': 'offline',
  };

  /// Memindahkan data legacy (user_id = -1) ke [userId] dalam satu transaksi.
  Future<void> reassignLegacyData(int userId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE tbl_riwayat SET user_id = ?, is_synch = 0 WHERE user_id = ?',
        [userId, DatabaseHelper.legacyUserId],
      );
      await _reassignLegacyPengaturan(txn, userId);
    });
  }

  Future<void> _reassignLegacyPengaturan(Transaction txn, int userId) async {
    final legacy = await txn.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [DatabaseHelper.legacyUserId],
      limit: 1,
    );
    if (legacy.isEmpty) return;

    final existing = await txn.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    final legacyRow = legacy.first;
    final untouched = isUntouchedPengaturan(legacyRow);

    if (existing.isEmpty) {
      await txn.update(
        'tbl_pengaturan',
        {'user_id': userId, 'is_synch': untouched ? 1 : 0},
        where: 'user_id = ?',
        whereArgs: [DatabaseHelper.legacyUserId],
      );
      return;
    }

    await _mergeLegacyIntoExisting(
      txn,
      userId,
      legacyRow,
      existing.first,
      untouched,
    );
  }

  Future<void> _mergeLegacyIntoExisting(
    Transaction txn,
    int userId,
    Map<String, dynamic> legacyRow,
    Map<String, dynamic> existingRow,
    bool untouched,
  ) async {
    final legacyTime = DateTime.tryParse(
      legacyRow['terakhir_diperbarui'] as String? ?? '',
    );
    final existingTime = DateTime.tryParse(
      existingRow['terakhir_diperbarui'] as String? ?? '',
    );
    final legacyIsNewer =
        legacyTime != null &&
        (existingTime == null || legacyTime.isAfter(existingTime));

    if (legacyIsNewer) {
      final merged = Map<String, dynamic>.from(legacyRow)
        ..remove('id')
        ..['user_id'] = userId;
      if (!untouched) merged['is_synch'] = 0;
      await txn.update(
        'tbl_pengaturan',
        merged,
        where: 'user_id = ?',
        whereArgs: [userId],
      );
    }

    await txn.delete(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [DatabaseHelper.legacyUserId],
    );
  }

  Future<Map<String, dynamic>> getPengaturan({int? userId}) async {
    final db = await database;
    final scope = _scope(userId);
    final res = await db.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [scope],
      limit: 1,
    );
    if (res.isNotEmpty) return res.first;

    final defaults = _defaultPengaturanRow(scope);
    await db.insert(
      'tbl_pengaturan',
      defaults,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    final inserted = await db.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [scope],
      limit: 1,
    );
    return inserted.isNotEmpty ? inserted.first : defaults;
  }

  /// Menjadikan baris bawaan sebagai baseline yang tidak perlu disinkronkan.
  Future<int> resetPengaturanBaseline({int? userId}) async {
    final db = await database;
    final scope = _scope(userId);
    final current = await getPengaturan(userId: scope);
    if (!isBaselinePengaturan(current)) return 0;

    return db.update(
      'tbl_pengaturan',
      {
        'terakhir_diperbarui': DatabaseHelper.baselineTimestamp,
        'field_timestamps': DatabaseHelper.baselineFieldTimestamps,
        'is_synch': 1,
      },
      where: 'user_id = ?',
      whereArgs: [scope],
    );
  }

  Future<int> updatePengaturan(
    Map<String, dynamic> data, {
    String? terakhirDiperbarui,
    int? userId,
  }) => updatePengaturanFields(
    data,
    terakhirDiperbarui: terakhirDiperbarui,
    userId: userId,
  );

  /// Memperbarui field pengaturan yang diberikan dan mencatat timestamp per-field.
  Future<int> updatePengaturanFields(
    Map<String, dynamic> fields, {
    String? terakhirDiperbarui,
    int? userId,
  }) async {
    final cleaned = _sanitizePengaturanFields(fields);
    if (cleaned.isEmpty) return 0;

    final db = await database;
    final scope = _scope(userId);
    final changedAt =
        terakhirDiperbarui ?? DateTime.now().toUtc().toIso8601String();
    final syncedChanges = cleaned.keys
        .where(DatabaseHelper.syncedPengaturanFields.contains)
        .toList();

    return db.transaction(
      (txn) => _applyPengaturanUpdate(
        txn,
        scope,
        cleaned,
        syncedChanges,
        changedAt,
      ),
    );
  }

  Map<String, dynamic> _sanitizePengaturanFields(Map<String, dynamic> fields) {
    return Map<String, dynamic>.from(fields)
      ..remove('id')
      ..remove('user_id')
      ..remove('is_synch')
      ..remove('field_timestamps')
      ..remove('terakhir_diperbarui');
  }

  Future<int> _applyPengaturanUpdate(
    Transaction txn,
    int scope,
    Map<String, dynamic> cleaned,
    List<String> syncedChanges,
    String changedAt,
  ) async {
    final current = await _ensurePengaturanRow(txn, scope);
    if (syncedChanges.isEmpty) {
      return txn.update(
        'tbl_pengaturan',
        cleaned,
        where: 'user_id = ?',
        whereArgs: [scope],
      );
    }

    final timestamps = DatabaseHelper.decodeFieldTimestamps(
      current['field_timestamps'],
      current['terakhir_diperbarui'] as String?,
    );
    for (final field in syncedChanges) {
      timestamps[field] = changedAt;
    }

    return txn.update(
      'tbl_pengaturan',
      {
        ...cleaned,
        'field_timestamps': jsonEncode(timestamps),
        'terakhir_diperbarui': DatabaseHelper.maxTimestamp(timestamps.values),
        'is_synch': 0,
      },
      where: 'user_id = ?',
      whereArgs: [scope],
    );
  }

  Future<Map<String, dynamic>> _ensurePengaturanRow(
    Transaction txn,
    int scope,
  ) async {
    var rows = await txn.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [scope],
      limit: 1,
    );
    if (rows.isNotEmpty) return rows.first;

    await txn.insert(
      'tbl_pengaturan',
      _defaultPengaturanRow(scope),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    rows = await txn.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [scope],
      limit: 1,
    );
    return rows.first;
  }

  Future<Map<String, dynamic>?> getUnsyncedPengaturan({int? userId}) async {
    final db = await database;
    final res = await db.query(
      'tbl_pengaturan',
      where: 'user_id = ? AND is_synch = ?',
      whereArgs: [_scope(userId), 0],
      limit: 1,
    );
    if (res.isEmpty) return null;

    final row = res.first;
    return isUntouchedPengaturan(row) ? null : row;
  }

  Future<int> confirmPengaturanSynced(
    String terakhirDiperbarui, {
    int? userId,
  }) async {
    final db = await database;
    return db.transaction(
      (txn) => txn.update(
        'tbl_pengaturan',
        {'is_synch': 1},
        where: 'user_id = ? AND terakhir_diperbarui = ? AND is_synch = 0',
        whereArgs: [_scope(userId), terakhirDiperbarui],
      ),
    );
  }

  /// Menggabungkan pengaturan server dengan lokal memakai aturan "terbaru menang" per-field.
  Future<int> applyServerPengaturan(
    Map<String, dynamic> data, {
    int? userId,
    bool markSynced = true,
    String? expectedLocalTimestamp,
  }) async {
    final db = await database;
    final scope = _scope(userId);
    final changed = await db.transaction(
      (txn) => _mergeServerPengaturan(
        txn,
        scope,
        data,
        markSynced: markSynced,
        expectedLocalTimestamp: expectedLocalTimestamp,
      ),
    );
    if (changed > 0) _notifyDatabaseChanged();
    return changed;
  }

  Future<int> _mergeServerPengaturan(
    Transaction txn,
    int scope,
    Map<String, dynamic> data, {
    required bool markSynced,
    required String? expectedLocalTimestamp,
  }) async {
    final rows = await txn.query(
      'tbl_pengaturan',
      where: 'user_id = ?',
      whereArgs: [scope],
      limit: 1,
    );
    if (rows.isEmpty) return 0;

    final current = rows.first;
    final values = _resolveServerFields(current, data);
    final localUnchanged =
        expectedLocalTimestamp == null ||
        current['terakhir_diperbarui'] == expectedLocalTimestamp;
    if (markSynced && localUnchanged) {
      values['is_synch'] = 1;
    }

    return txn.update(
      'tbl_pengaturan',
      values,
      where: 'user_id = ?',
      whereArgs: [scope],
    );
  }

  Map<String, dynamic> _resolveServerFields(
    Map<String, dynamic> current,
    Map<String, dynamic> data,
  ) {
    final localTs = DatabaseHelper.decodeFieldTimestamps(
      current['field_timestamps'],
      current['terakhir_diperbarui'] as String?,
    );
    final serverTs = DatabaseHelper.decodeFieldTimestamps(
      data['field_timestamps'],
      data['terakhir_diperbarui'] as String?,
    );

    final values = <String, dynamic>{};
    final mergedTs = Map<String, String>.from(localTs);

    for (final field in DatabaseHelper.syncedPengaturanFields) {
      final serverValue = data[field];
      final serverTime = DateTime.tryParse(serverTs[field] ?? '');
      if (serverValue == null || serverTime == null) continue;

      final localTime = DateTime.tryParse(localTs[field] ?? '');
      if (localTime != null && serverTime.isBefore(localTime)) continue;

      values[field] = _normalizePengaturanValue(field, serverValue);
      mergedTs[field] = serverTs[field]!;
    }

    values['field_timestamps'] = jsonEncode(mergedTs);
    values['terakhir_diperbarui'] = DatabaseHelper.maxTimestamp(mergedTs.values);
    return values;
  }

  dynamic _normalizePengaturanValue(String field, dynamic value) {
    switch (field) {
      case 'otomatis_putar':
        if (value is bool) return value ? 1 : 0;
        return (value as num?)?.toInt() ?? 1;
      case 'kecepatan_suara':
        return (value as num?)?.toDouble() ?? 1.0;
      case 'ukuran_teks':
        return (value as num?)?.toInt() ?? 18;
      default:
        return value;
    }
  }
}
