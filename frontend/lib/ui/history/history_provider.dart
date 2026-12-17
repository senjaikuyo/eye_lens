import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/sync/sync_service.dart';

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
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final SyncService _syncService = SyncService.instance;

  HistoryStatus _status = HistoryStatus.idle;
  List<HistoryModel> _items = [];
  bool _disposed = false;
  String? _errorMessage;

  HistoryProvider() {
    _dbHelper.addListener(_onDatabaseScopeChanged);
    loadRiwayat();
  }

  HistoryStatus get status => _status;
  List<HistoryModel> get items => List.unmodifiable(_items);
  bool get isLoading => _status == HistoryStatus.loading;
  bool get isSyncing => _status == HistoryStatus.syncing;
  bool get isEmpty => _items.isEmpty;
  String? get errorMessage => _errorMessage;

  void _onDatabaseScopeChanged() {
    if (_disposed) return;
    loadRiwayat();
  }

  @override
  void dispose() {
    _disposed = true;
    _dbHelper.removeListener(_onDatabaseScopeChanged);
    super.dispose();
  }

  Future<void> loadRiwayat() async {
    if (_disposed) return;
    _status = HistoryStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      _items = await _dbHelper.getRiwayatModelList();
      _status = HistoryStatus.idle;
    } catch (_) {
      _errorMessage = 'Gagal memuat riwayat';
      _items = [];
      _status = HistoryStatus.error;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<HistoryModel?> addRiwayat({
    required String text,
    required String sumber,
    String? customTitle,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return null;

    final model = _buildModel(cleanText, sumber, customTitle);
    try {
      final id = await _dbHelper.insertRiwayatModel(model);
      final savedModel = model.copyWith(idRiwayat: id);
      await loadRiwayat();
      unawaited(syncToServer());
      return savedModel;
    } catch (_) {
      _errorMessage = 'Gagal menyimpan riwayat';
      _status = HistoryStatus.error;
      if (!_disposed) notifyListeners();
      return null;
    }
  }

  Future<bool> syncToServer() async {
    if (isSyncing) return false;
    _status = HistoryStatus.syncing;
    if (!_disposed) notifyListeners();

    try {
      final result = await _syncService.syncPending();
      if (result.success) {
        _items = await _dbHelper.getRiwayatModelList();
      }
      _status = HistoryStatus.idle;
      return result.success;
    } catch (e) {
      debugPrint('Error syncing history: ${e.runtimeType}');
      _status = HistoryStatus.error;
      return false;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<bool> deleteRiwayat(int idRiwayat) async {
    try {
      final rows = await _dbHelper.deleteRiwayatById(idRiwayat);
      if (rows <= 0) return false;
      _items.removeWhere((item) => item.idRiwayat == idRiwayat);
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Gagal menghapus riwayat';
      _status = HistoryStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<bool> clearAll() async {
    try {
      await _dbHelper.clearAllRiwayat();
      _items.clear();
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Gagal membersihkan riwayat';
      _status = HistoryStatus.error;
      notifyListeners();
      return false;
    }
  }

  HistoryModel _buildModel(
    String cleanText,
    String sumber,
    String? customTitle,
  ) {
    final title = _resolveTitle(cleanText, customTitle);
    final wordCount = cleanText
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .length;
    return HistoryModel(
      clientUuid: DatabaseHelper.newClientUuid(),
      judul: title,
      isiTeks: cleanText,
      jumlahKata: wordCount,
      sumber: sumber,
      waktu: DateTime.now().toIso8601String(),
      statusSinkron: 0,
    );
  }

  String _resolveTitle(String cleanText, String? customTitle) {
    if (customTitle != null && customTitle.isNotEmpty) return customTitle;
    final firstLine = cleanText.split('\n').first.trim();
    if (firstLine.length > 30) return '${firstLine.substring(0, 30)}...';
    return firstLine.isNotEmpty ? firstLine : 'Teks Pindaian';
  }
}
