import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/services/sync/riwayat_delete_queue.dart';
import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/services/sync/sync_service.dart';
import 'package:eye_lens/ui/history/history_dummy_seeder.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/history_view_mode.dart';
import 'package:eye_lens/ui/history/history_view_preferences.dart';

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
  final HistoryViewPreferences _viewPreferences;

  List<HistoryModel> _allItems = [];
  HistoryTimeFilter _timeFilter = HistoryTimeFilter.all;
  HistoryViewMode _viewMode = HistoryViewMode.photo;
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _disposed = false;
  bool _viewModeChangedByUser = false;
  String? _errorMessage;
  int _loadRequest = 0;

  HistoryProvider({
    DatabaseHelper? dbHelper,
    SyncService? syncService,
    RiwayatPhotoStore? photoStore,
    HistoryViewPreferences? viewPreferences,
  }) : _dbHelper = dbHelper ?? DatabaseHelper.instance,
       _syncService = syncService ?? SyncService.instance,
       _photoStore = photoStore ?? RiwayatPhotoStore.instance,
       _viewPreferences = viewPreferences ?? HistoryViewPreferences.instance {
    _dbHelper.addListener(_onDatabaseScopeChanged);
    unawaited(_restoreViewMode());
  }

  HistoryStatus get status {
    if (_isLoading) return HistoryStatus.loading;
    if (_isSyncing) return HistoryStatus.syncing;
    if (_errorMessage != null) return HistoryStatus.error;
    return HistoryStatus.idle;
  }

  /// Daftar riwayat setelah filter waktu diterapkan.
  List<HistoryModel> get items {
    if (_timeFilter == HistoryTimeFilter.all) {
      return List.unmodifiable(_allItems);
    }
    final now = DateTime.now();
    return List.unmodifiable(
      _allItems.where(
        (item) => _timeFilter.matches(item.waktuDateTime, now: now),
      ),
    );
  }

  /// Seluruh riwayat tanpa filter, dipakai untuk menghitung total.
  List<HistoryModel> get allItems => List.unmodifiable(_allItems);

  HistoryTimeFilter get timeFilter => _timeFilter;
  HistoryViewMode get viewMode => _viewMode;
  RiwayatPhotoStore get photoStore => _photoStore;
  bool get hasActiveFilter => _timeFilter != HistoryTimeFilter.all;
  bool get hasItems => _allItems.isNotEmpty;
  int get totalCount => _allItems.length;
  int get filteredCount => items.length;
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  bool get isEmpty => _allItems.isEmpty;
  String? get errorMessage => _errorMessage;

  void _onDatabaseScopeChanged() {
    if (_disposed) return;
    _timeFilter = HistoryTimeFilter.all;
    loadRiwayat();
  }

  @override
  void dispose() {
    _disposed = true;
    _dbHelper.removeListener(_onDatabaseScopeChanged);
    super.dispose();
  }

  Future<void> _restoreViewMode() async {
    final mode = await _viewPreferences.load();
    if (_disposed || _viewModeChangedByUser || mode == _viewMode) return;
    _viewMode = mode;
    notifyListeners();
  }

  Future<void> setViewMode(HistoryViewMode mode) async {
    if (_viewMode == mode) return;
    _viewModeChangedByUser = true;
    _viewMode = mode;
    notifyListeners();
    await _viewPreferences.save(mode);
  }

  void applyTimeFilter(HistoryTimeFilter filter) {
    if (_timeFilter == filter) return;
    _timeFilter = filter;
    notifyListeners();
  }

  void resetFilters() {
    if (_timeFilter == HistoryTimeFilter.all) return;
    _timeFilter = HistoryTimeFilter.all;
    notifyListeners();
  }

  /// Mengisi ulang data contoh (khusus debug) tanpa memicu sinkronisasi.
  Future<int> seedDummyRiwayat() async {
    try {
      final inserted = await HistoryDummySeeder.seed();
      if (inserted > 0) {
        _timeFilter = HistoryTimeFilter.all;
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
    final request = ++_loadRequest;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final items = await _dbHelper.getRiwayatModelList();
      if (_disposed || request != _loadRequest) return;
      _allItems = items;
      if (_allItems.any((item) => item.fotoPath != null)) {
        await _purgeOrphanPhotos();
      }
    } catch (_) {
      if (_disposed || request != _loadRequest) return;
      _errorMessage = 'Gagal memuat riwayat';
      _allItems = [];
    } finally {
      if (!_disposed && request == _loadRequest) {
        _isLoading = false;
        notifyListeners();
      }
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
        await loadRiwayat();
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
      var clientUuid = '';
      for (final item in _allItems) {
        if (item.idRiwayat == idRiwayat) {
          fotoPath = item.fotoPath;
          clientUuid = item.clientUuid;
          break;
        }
      }
      // Antrekan dulu agar sinkron yang sedang berjalan tidak memunculkannya lagi.
      await RiwayatDeleteQueue.add(_dbHelper.currentUserId, clientUuid);
      final rows = await _dbHelper.deleteRiwayatById(idRiwayat);
      if (rows <= 0) return false;
      _allItems.removeWhere((item) => item.idRiwayat == idRiwayat);
      if (_allItems.isEmpty) _timeFilter = HistoryTimeFilter.all;
      _errorMessage = null;
      if (!_disposed) notifyListeners();
      if (fotoPath != null) await _photoStore.deletePhoto(fotoPath);
      unawaited(syncToServer());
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
      await RiwayatDeleteQueue.add(
        _dbHelper.currentUserId,
        RiwayatDeleteQueue.all,
      );
      await _dbHelper.clearAllRiwayat();
      _allItems.clear();
      _timeFilter = HistoryTimeFilter.all;
      _errorMessage = null;
      if (!_disposed) notifyListeners();
      await _photoStore.deletePhotos(fotoPaths);
      unawaited(syncToServer());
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
