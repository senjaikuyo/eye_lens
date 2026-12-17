import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/services/sync/sync_service.dart';
import 'package:eye_lens/ui/history/history_dummy_seeder.dart';
import 'package:eye_lens/ui/history/history_filter.dart';

/// Status pemuatan dan sinkronisasi daftar riwayat scan.
enum HistoryStatus { idle, loading, syncing, error }

/// State daftar riwayat pindaian lokal & pemicu sinkronisasi ke backend.
///
/// Alur Scan & OCR (Langkah 3 dari 4):
/// 1. [ScanningScreen] / [ScanCaptureController] — ambil foto & cek blur
/// 2. [OcrService] — jalankan OCR menjadi teks terformat
/// 3. [HistoryProvider] *(di sini)* — simpan riwayat ke [DatabaseHelper] & sync
/// 4. [SpeechScreen] — tampilkan teks & bacakan dengan TTS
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

  HistoryStatus get status {
    if (_isLoading) return HistoryStatus.loading;
    if (_isSyncing) return HistoryStatus.syncing;
    if (_errorMessage != null) return HistoryStatus.error;
    return HistoryStatus.idle;
  }

  /// Daftar riwayat setelah filter diterapkan.
  List<HistoryModel> get items {
    if (!_filter.isActive) return List.unmodifiable(_allItems);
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

  void _onDatabaseScopeChanged() {
    if (_disposed) return;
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
        _filter = const HistoryFilter();
        await loadRiwayat();
      }
      return inserted;
    } catch (_) {
      _errorMessage = 'Gagal membuat data dummy';
      if (!_disposed) notifyListeners();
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
    } catch (_) {
      _errorMessage = 'Gagal memuat riwayat';
      _allItems = [];
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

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

    final model = _buildModel(
      cleanText,
      sumber,
      customTitle,
      clientUuid: clientUuid,
      fotoPath: fotoPath,
    );
    try {
      final id = await _dbHelper.insertRiwayatModel(model);
      final savedModel = model.copyWith(idRiwayat: id);
      await loadRiwayat();
      unawaited(syncToServer());
      return savedModel;
    } catch (_) {
      _errorMessage = 'Gagal menyimpan riwayat';
      if (!_disposed) notifyListeners();
      return null;
    }
  }

  Future<bool> syncToServer() async {
    if (_isSyncing) return false;
    _isSyncing = true;
    if (!_disposed) notifyListeners();

    try {
      final result = await _syncService.syncPending();
      if (result.success) {
        _allItems = await _dbHelper.getRiwayatModelList();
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
      if (!_disposed) notifyListeners();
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
      if (rows <= 0) return false;
      _allItems.removeWhere((item) => item.idRiwayat == idRiwayat);
      if (_allItems.isEmpty) _filter = const HistoryFilter();
      _errorMessage = null;
      if (!_disposed) notifyListeners();
      if (fotoPath != null) await _photoStore.deletePhoto(fotoPath);
      return true;
    } catch (_) {
      _errorMessage = 'Gagal menghapus riwayat';
      if (!_disposed) notifyListeners();
      return false;
    }
  }

  Future<bool> clearAll() async {
    try {
      final fotoPaths = await _dbHelper.getRiwayatFotoPaths();
      await _dbHelper.clearAllRiwayat();
      _allItems.clear();
      _filter = const HistoryFilter();
      _errorMessage = null;
      if (!_disposed) notifyListeners();
      await _photoStore.deletePhotos(fotoPaths);
      return true;
    } catch (_) {
      _errorMessage = 'Gagal membersihkan riwayat';
      if (!_disposed) notifyListeners();
      return false;
    }
  }

  HistoryModel _buildModel(
    String cleanText,
    String sumber,
    String? customTitle, {
    String? clientUuid,
    String? fotoPath,
  }) {
    final title = _resolveTitle(cleanText, customTitle);
    final wordCount = cleanText
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .length;
    return HistoryModel(
      clientUuid: clientUuid ?? DatabaseHelper.newClientUuid(),
      judul: title,
      isiTeks: cleanText,
      jumlahKata: wordCount,
      sumber: sumber,
      waktu: DateTime.now().toIso8601String(),
      statusSinkron: 0,
      fotoPath: fotoPath,
    );
  }

  String _resolveTitle(String cleanText, String? customTitle) {
    if (customTitle != null && customTitle.isNotEmpty) return customTitle;
    final firstLine = cleanText.split('\n').first.trim();
    if (firstLine.length > 30) return '${firstLine.substring(0, 30)}...';
    return firstLine.isNotEmpty ? firstLine : 'Teks Pindaian';
  }
}
