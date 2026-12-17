import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/core/models/history_model.dart';
import 'package:eye_lens/core/services/database_helper.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';
import 'package:eye_lens/core/services/sync_service.dart';
import 'package:eye_lens/features/history/logic/history_dummy_seeder.dart';
import 'package:eye_lens/features/history/logic/history_filter.dart';

class HistoryProvider extends ChangeNotifier {
  final DatabaseHelper _dbHelper;
  final SyncService _syncService;
  final RiwayatPhotoStore _photoStore;

  List<HistoryModel> _allItems = [];
  HistoryFilter _filter = const HistoryFilter();
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _disposed = false;
  String? _errorMessage;

  /// Daftar riwayat setelah filter diterapkan.
  List<HistoryModel> get items {
    if (!_filter.isActive) {
      return List.unmodifiable(_allItems);
    }
    final now = DateTime.now();
    return List.unmodifiable(
      _allItems.where((item) => _filter.matches(item, now: now)),
    );
  }

  /// Seluruh riwayat tanpa filter, dipakai untuk menghitung total.
  List<HistoryModel> get allItems => List.unmodifiable(_allItems);

  HistoryFilter get filter => _filter;
  bool get hasActiveFilters => _filter.isActive;
  bool get hasItems => _allItems.isNotEmpty;
  int get totalCount => _allItems.length;
  int get filteredCount => items.length;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  bool get isEmpty => _allItems.isEmpty;
  String? get errorMessage => _errorMessage;

  HistoryProvider({
    DatabaseHelper? dbHelper,
    SyncService? syncService,
    RiwayatPhotoStore? photoStore,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _syncService = syncService ?? SyncService.instance,
       _photoStore = photoStore ?? RiwayatPhotoStore.instance {
    _dbHelper.addListener(_onDatabaseScopeChanged);
    loadRiwayat();
  }

  void _onDatabaseScopeChanged() {
    if (_disposed) return;
    // Filter milik pengguna sebelumnya tidak boleh terbawa ke pengguna lain.
    _filter = const HistoryFilter();
    loadRiwayat();
  }

  @override
  void dispose() {
    _disposed = true;
    _dbHelper.removeListener(_onDatabaseScopeChanged);
    super.dispose();
  }

  void applyFilter(HistoryFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    notifyListeners();
  }

  void resetFilters() {
    if (!_filter.isActive) return;
    _filter = const HistoryFilter();
    notifyListeners();
  }

  /// Mengisi ulang data contoh (khusus debug) tanpa memicu sinkronisasi.
  Future<int> seedDummyRiwayat() async {
    try {
      final inserted = await HistoryDummySeeder.seed();
      if (inserted > 0) {
        // Pastikan data contoh langsung terlihat tanpa terhalang filter lama.
        _filter = const HistoryFilter();
        await loadRiwayat();
      }
      return inserted;
    } catch (e) {
      _errorMessage = 'Gagal membuat data dummy';
      notifyListeners();
      return 0;
    }
  }

  Future<void> loadRiwayat() async {
    if (_disposed) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _allItems = await _dbHelper.getRiwayatModelList();
      if (_allItems.any((item) => item.fotoPath != null)) {
        await _purgeOrphanPhotos();
      }
    } catch (e) {
      _errorMessage = 'Gagal memuat riwayat';
      _allItems = [];
    } finally {
      _isLoading = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  /// Membersihkan file foto yang tidak lagi punya baris riwayat (mis. terkena
  /// retensi 50 item tersinkron yang dijalankan trigger SQLite).
  ///
  /// Pemanggil hanya menjalankannya bila ada riwayat berfoto pada scope aktif
  /// agar pemuatan riwayat tanpa foto tidak menambah query yang tidak perlu.
  Future<void> _purgeOrphanPhotos() async {
    try {
      final referenced = await _dbHelper.getAllFotoPaths();
      await _photoStore.purgeOrphans(referenced);
    } catch (_) {
      // Best-effort: kegagalan pembersihan tidak boleh mengganggu UI riwayat.
    }
  }

  Future<HistoryModel?> addRiwayat({
    required String text,
    required String sumber,
    String? customTitle,
    String? clientUuid,
    String? fotoPath,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return null;

    String title = customTitle ?? '';
    if (title.isEmpty) {
      final firstLine = cleanText.split('\n').first.trim();
      if (firstLine.length > 30) {
        title = '${firstLine.substring(0, 30)}...';
      } else if (firstLine.isNotEmpty) {
        title = firstLine;
      } else {
        title = 'Teks Pindaian';
      }
    }

    final wordCount = cleanText
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .length;
    final waktu = DateTime.now().toIso8601String();

    final model = HistoryModel(
      clientUuid: clientUuid ?? DatabaseHelper.newClientUuid(),
      judul: title,
      isiTeks: cleanText,
      jumlahKata: wordCount,
      sumber: sumber,
      waktu: waktu,
      statusSinkron: 0,
      fotoPath: fotoPath,
    );

    try {
      final id = await _dbHelper.insertRiwayatModel(model);
      final savedModel = model.copyWith(idRiwayat: id);

      // Reload agar trigger data di SQLite langsung sinkron dengan list di UI
      await loadRiwayat();

      // Otomatis mencoba sinkron saat ada data baru. Jika offline, status
      // lokal tetap 0 dan akan dicoba lagi oleh SyncCoordinator.
      unawaited(syncToServer());

      return savedModel;
    } catch (e) {
      _errorMessage = 'Gagal menyimpan riwayat';
      notifyListeners();
      return null;
    }
  }

  /// Menjalankan proses sinkronisasi riwayat lokal ke server.
  /// Kredensial diambil oleh [SyncService] dari AuthService, bukan dari UI.
  Future<bool> syncToServer() async {
    if (_isSyncing) {
      return false;
    }

    _isSyncing = true;
    notifyListeners();

    try {
      final result = await _syncService.syncPending();
      if (result.success) {
        // Muat ulang agar indikator is_synch = 1 tampil di UI.
        _allItems = await _dbHelper.getRiwayatModelList();
        // Retensi 50 item tersinkron dapat menghapus baris; bersihkan fotonya.
        if (_allItems.any((item) => item.fotoPath != null)) {
          await _purgeOrphanPhotos();
        }
      }
      return result.success;
    } catch (e) {
      debugPrint('Error syncing history: ${e.runtimeType}');
      return false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<bool> deleteRiwayat(int idRiwayat) async {
    try {
      String? fotoPath;
      for (final item in _allItems) {
        if (item.idRiwayat == idRiwayat) {
          fotoPath = item.fotoPath;
          break;
        }
      }
      final rows = await _dbHelper.deleteRiwayatById(idRiwayat);
      if (rows > 0) {
        _allItems.removeWhere((item) => item.idRiwayat == idRiwayat);
        if (_allItems.isEmpty) {
          _filter = const HistoryFilter();
        }
        _errorMessage = null;
        notifyListeners();
        if (fotoPath != null) {
          await _photoStore.deletePhoto(fotoPath);
        }
        return true;
      }
    } catch (e) {
      _errorMessage = 'Gagal menghapus riwayat';
      notifyListeners();
    }
    return false;
  }

  Future<bool> clearAll() async {
    try {
      final fotoPaths = await _dbHelper.getRiwayatFotoPaths();
      await _dbHelper.clearAllRiwayat();
      _allItems.clear();
      _filter = const HistoryFilter();
      _errorMessage = null;
      notifyListeners();
      await _photoStore.deletePhotos(fotoPaths);
      return true;
    } catch (e) {
      _errorMessage = 'Gagal membersihkan riwayat';
      notifyListeners();
      return false;
    }
  }
}
