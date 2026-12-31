import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/models/ocr_element.dart';
import 'package:eye_lens/services/camera/camera_lifecycle_manager.dart';
import 'package:eye_lens/services/camera/camera_service.dart';
import 'package:eye_lens/services/camera/image_blur_detector.dart';
import 'package:eye_lens/services/gallery/gallery_thumbnail_service.dart';
import 'package:eye_lens/services/hardware/hardware_key_service.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/services/ocr/ocr_service.dart';
import 'package:eye_lens/services/ocr/ocr_text_validator.dart';
import 'package:eye_lens/services/speech/tts_service.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/utils/image_cache_cleanup.dart';
import 'package:eye_lens/utils/image_dimension_helper.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';
import 'package:eye_lens/services/ocr/gemini_ocr_api_service.dart';
import 'package:eye_lens/services/ocr/ocr_preprocessor.dart';
import 'package:eye_lens/services/ocr/ocr_connectivity_service.dart';

/// Status siklus kerja layar pemindaian kamera & OCR.
enum ScanStatus { initializing, ready, processingOcr, noTextFound, error }

/// Hasil sukses pemindaian dari kamera atau galeri.
class ScanCaptureSuccess {
  final String text;
  final String source;
  final Uint8List? imageBytes;
  final OcrResult? ocrResult;

  /// True bila teks dibaca Gemini online, false bila PaddleOCR offline.
  final bool usedOnlineOcr;

  const ScanCaptureSuccess({
    required this.text,
    required this.source,
    required this.imageBytes,
    required this.ocrResult,
    this.usedOnlineOcr = false,
  });
}

/// Controller alur pemindaian kamera & galeri.
class ScanCaptureController extends ChangeNotifier {
  final CameraService cameraService = CameraService();
  final OcrService _ocrService = OcrService();
  final ImagePicker _imagePicker = ImagePicker();
  final HardwareKeyService _hardwareKeyService = HardwareKeyService();
  final TtsService _ttsService = TtsService();
  final GalleryThumbnailService _galleryThumbnailService;

  final SettingsProvider settingsProvider;
  final OcrConnectivityService _connectivityService;
  final GeminiOcrApiService _geminiOcrService;

  ScanCaptureController({
    required this.settingsProvider,
    GalleryThumbnailService? galleryThumbnailService,
    OcrConnectivityService? connectivityService,
    GeminiOcrApiService? geminiOcrService,
  }) : _galleryThumbnailService =
           galleryThumbnailService ?? GalleryThumbnailService.instance,
       _connectivityService = connectivityService ?? OcrConnectivityService(),
       _geminiOcrService = geminiOcrService ?? GeminiOcrApiService();

  ScanStatus _status = ScanStatus.initializing;
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 10.0;
  bool _isFlashOn = false;

  String _alertTitle = '';
  String _alertMessage = '';
  Timer? _alertTimer;

  // Notifikasi fallback OCR.

  // Status koneksi internet dan notifikasi sementara di halaman kamera.
  Timer? _connectivityTimer;
  Timer? _ocrStatusNoticeTimer;
  bool _isOnlineAvailable = false;
  bool _isCheckingConnectivity = false;
  bool _isOcrStatusNoticeVisible = false;
  bool? _lastConnectivityStatus;

  bool _disposed = false;
  Uint8List? _galleryThumbnail;
  bool _isGalleryThumbnailLoading = false;
  int _thumbnailRequestId = 0;

  ScanStatus get status => _status;
  bool get isProcessingOcr => _status == ScanStatus.processingOcr;
  bool get isNoTextAlertVisible => _status == ScanStatus.noTextFound;
  bool get isCameraStarting => cameraService.status == CameraStatus.starting;
  bool get isCameraError => cameraService.status == CameraStatus.error;
  bool get isCameraReady => cameraService.isInitialized;

  double get currentZoom => _currentZoom;
  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;

  bool get isFlashOn => _isFlashOn;

  String get alertTitle => _alertTitle;
  String get alertMessage => _alertMessage;

  bool get isOcrOnlineAvailable => _isOnlineAvailable;
  bool get isOcrConnectivityChecking => _isCheckingConnectivity;
  bool get isOcrStatusNoticeVisible => _isOcrStatusNoticeVisible;
  bool get isOcrManualOffline => settingsProvider.modePembacaan == 'offline';

  void _updateConnectivityStatus(bool isOnline) {
    if (_disposed) return;

    final hasStatusChanged = _lastConnectivityStatus != isOnline;
    _lastConnectivityStatus = isOnline;
    _isOnlineAvailable = isOnline;

    // Tampilkan saat pemeriksaan pertama selesai atau status berubah.
    if (hasStatusChanged) {
      _ocrStatusNoticeTimer?.cancel();
      _isOcrStatusNoticeVisible = true;
      _ocrStatusNoticeTimer = Timer(const Duration(seconds: 3), () {
        if (_disposed) return;
        _isOcrStatusNoticeVisible = false;
        _notify();
      });
    }

    _notify();
  }

  Uint8List? get galleryThumbnail => _galleryThumbnail;
  bool get isGalleryThumbnailLoading => _isGalleryThumbnailLoading;

  Future<void> refreshOcrConnectivity() async {
    if (_disposed || _isCheckingConnectivity) return;

    // Mode Offline benar-benar offline: tidak ada pemeriksaan koneksi
    // (ping jaringan) sama sekali. Timer tetap jalan agar pemeriksaan
    // lanjut lagi bila pengguna pindah ke Otomatis.
    if (isOcrManualOffline) {
      _isOcrStatusNoticeVisible = false;
      return;
    }

    _isCheckingConnectivity = true;
    _notify();

    final result = await _connectivityService.hasInternetAccess();

    if (_disposed) return;

    _isCheckingConnectivity = false;
    _updateConnectivityStatus(result);
  }

  Future<void> initialize({required VoidCallback onHardwareCapture}) async {
    cameraService.lifecycle.addListener(_syncFromCamera);

    _hardwareKeyService.startListening(() {
      if (!_disposed && !isProcessingOcr && cameraService.isInitialized) {
        onHardwareCapture();
      }
    });

    final ok = await cameraService.initialize();

    if (_disposed) return;

    await settingsProvider.initialized;
    if (_disposed) return;

    unawaited(refreshOcrConnectivity());
    _connectivityTimer?.cancel();
    _connectivityTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(refreshOcrConnectivity()),
    );

    if (ok) {
      _syncFromCamera();
      unawaited(_ocrService.prewarm());
    }

    unawaited(refreshGalleryThumbnail(requestPermission: true));
  }

  /// Memuat ulang thumbnail foto terbaru dari galeri.
  Future<void> refreshGalleryThumbnail({bool requestPermission = false}) async {
    if (_disposed) return;

    if (_isGalleryThumbnailLoading && !requestPermission) return;

    final requestId = ++_thumbnailRequestId;

    if (!_isGalleryThumbnailLoading) {
      _isGalleryThumbnailLoading = true;
      _notify();
    }

    final bytes = await _galleryThumbnailService.loadLatestThumbnail(
      requestPermission: requestPermission,
    );

    if (_disposed || requestId != _thumbnailRequestId) return;

    _galleryThumbnail = bytes;
    _isGalleryThumbnailLoading = false;
    _notify();
  }

  void pauseCamera() => cameraService.stop();

  void resumeCamera({required bool isCurrentRoute}) {
    if (!isCurrentRoute || isProcessingOcr) return;
    cameraService.start();
  }

  void updateZoom(double newZoom) {
    final clamped = newZoom.clamp(_minZoom, _maxZoom);

    if ((clamped - _currentZoom).abs() <= 0.01) return;

    _currentZoom = clamped;
    cameraService.setZoom(clamped);
    _notify();
  }

  Future<void> toggleFlash() async {
    _isFlashOn = await cameraService.toggleFlash();
    _notify();
  }

  void dismissNoTextAlert() {
    _alertTimer?.cancel();

    if (!isNoTextAlertVisible) return;

    _status = ScanStatus.ready;
    _notify();
  }

  /// Mengambil foto dari kamera dan menjalankan OCR.
  Future<ScanCaptureSuccess?> captureFromCamera({
    required AppStrings strings,
    required ValueChanged<String> onAnnounce,
    VoidCallback? onCaptureError,
  }) async {
    if (isProcessingOcr) return null;

    if (!cameraService.isInitialized) {
      onCaptureError?.call();
      onAnnounce(strings.captureFailed);
      return null;
    }

    dismissNoTextAlert();
    HapticFeedback.mediumImpact();
    _setStatus(ScanStatus.processingOcr);
    _warmUpOnline();

    try {
      final bytes = await cameraService.captureFrameToRAM();

      if (_disposed || bytes == null) {
        _setStatus(ScanStatus.ready);
        return null;
      }

      final stopFuture = cameraService.stop();
      final metadata = cameraService.lastCaptureMetadata;
      final (ocrResult, usedOnlineOcr) = await _processSelectedOcr(
        bytes,
        captureMetadata: metadata,
      );

      await stopFuture;

      return await _validateOrAlert(
        ocrResult: ocrResult,
        usedOnlineOcr: usedOnlineOcr,
        bytes: bytes,
        source: 'kamera',
        strings: strings,
        onAnnounce: onAnnounce,
      );
    } catch (e) {
      debugPrint('[ScanCaptureController] Tangkap & OCR gagal: $e');

      if (!_disposed) {
        cameraService.start();
        unawaited(
          _reportCaptureFailure(
            strings: strings,
            onAnnounce: onAnnounce,
            onCaptureError: onCaptureError,
          ),
        );
      }

      _setStatus(ScanStatus.ready);
      return null;
    }
  }

  /// Kegagalan harus terdengar dan terlihat, bukan diam saja.
  Future<void> _reportCaptureFailure({
    required AppStrings strings,
    required ValueChanged<String> onAnnounce,
    VoidCallback? onCaptureError,
  }) async {
    if (_disposed) return;
    final message = strings.captureFailed;
    onCaptureError?.call();
    onAnnounce(message);
    _ttsService
        .speakAlert(
          message,
          languageCode: strings.isIndonesian ? 'id-ID' : 'en-US',
        )
        .ignore();
  }

  /// Mengambil gambar dari galeri dan menjalankan OCR.
  Future<ScanCaptureSuccess?> pickFromGallery({
    required AppStrings strings,
    required ValueChanged<String> onAnnounce,
    required VoidCallback onGalleryError,
  }) async {
    if (isProcessingOcr) return null;

    dismissNoTextAlert();
    HapticFeedback.selectionClick();

    await cameraService.stop();

    XFile? picked;

    try {
      picked = await _imagePicker.pickImage(source: ImageSource.gallery);

      if (picked == null || _disposed) {
        cameraService.start();
        return null;
      }

      _setStatus(ScanStatus.processingOcr);
      _warmUpOnline();

      final original = await picked.readAsBytes();
      final size = await ImageDimensionHelper.getImageSize(original);
      final bytes = await ImageBlurDetector.boundGalleryImage(original);

      final metadata = <String, Object?>{
        'source': 'gallery',
        'originalWidth': size.width,
        'originalHeight': size.height,
        'resizedForMemoryBudget': !identical(original, bytes),
      };
      final (ocrResult, usedOnlineOcr) = await _processSelectedOcr(
        bytes,
        captureMetadata: metadata,
      );

      return await _validateOrAlert(
        ocrResult: ocrResult,
        usedOnlineOcr: usedOnlineOcr,
        bytes: bytes,
        source: 'galeri',
        strings: strings,
        onAnnounce: onAnnounce,
      );
    } catch (e) {
      debugPrint('[ScanCaptureController] Ambil galeri gagal: $e');

      if (!_disposed) {
        cameraService.start();
        onGalleryError();
      }

      _setStatus(ScanStatus.ready);
      return null;
    } finally {
      if (picked != null) {
        await _cleanupPickedFile(picked.path);
        unawaited(refreshGalleryThumbnail());
      }
    }
  }

  /// Menyimpan hasil pemindaian beserta foto lokalnya.
  Future<void> persistScanResult(
    HistoryProvider historyProvider,
    ScanCaptureSuccess res,
  ) async {
    final bytes = res.imageBytes;
    final clientUuid = DatabaseHelper.newClientUuid();

    final fotoPath = bytes == null
        ? null
        : await RiwayatPhotoStore.instance.savePhoto(
            bytes,
            clientUuid: clientUuid,
          );

    final saved = await historyProvider.addRiwayat(
      text: res.text,
      sumber: res.source,
      clientUuid: clientUuid,
      fotoPath: fotoPath,
    );

    if (saved == null && fotoPath != null) {
      await RiwayatPhotoStore.instance.deletePhoto(fotoPath);
    }
  }

  /// Memvalidasi hasil OCR sebelum diteruskan ke layar pembacaan.
  Future<ScanCaptureSuccess?> _validateOrAlert({
    required OcrResult ocrResult,
    required bool usedOnlineOcr,
    required Uint8List bytes,
    required String source,
    required AppStrings strings,
    required ValueChanged<String> onAnnounce,
  }) async {
    final check = OcrTextValidator.validateResult(ocrResult);

    if (_disposed) return null;

    if (!check.hasText) {
      cameraService.start();

      await _showNoTextAlert(
        title: check.getAlertTitle(strings),
        message: check.getAlertInstruction(strings),
        isIndo: strings.isIndonesian,
        onAnnounce: onAnnounce,
      );

      return null;
    }

    _setStatus(ScanStatus.ready);

    return ScanCaptureSuccess(
      text: check.text,
      source: source,
      imageBytes: bytes,
      ocrResult: ocrResult,
      usedOnlineOcr: usedOnlineOcr,
    );
  }

  /// Mulai menyambung ke server bila scan ini kemungkinan dibaca online.
  /// Mode offline tidak menyentuh jaringan sama sekali.
  void _warmUpOnline() {
    if (!isOcrManualOffline && _isOnlineAvailable) {
      unawaited(_geminiOcrService.warmUp());
    }
  }

  /// Memilih mesin OCR berdasarkan pengaturan pengguna.
  Future<(OcrResult, bool)> _processSelectedOcr(
    Uint8List bytes, {
    required Map<String, Object?> captureMetadata,
  }) async {
    await settingsProvider.initialized;

    if (_disposed) return (OcrResult.empty, false);

    final mode = settingsProvider.modePembacaan;
    debugPrint('[OCR] mode = $mode');

    Future<(OcrResult, bool)> readOffline() async => (
      await _ocrService.processImageWithCoordinates(
        bytes,
        captureMetadata: captureMetadata,
      ),
      false,
    );

    // Mode offline: selalu gunakan PaddleOCR.
    if (mode == 'offline') return readOffline();

    // Mode otomatis: pakai status dari pemeriksaan berkala.
    final hasInternet = await _connectivityService.canReadOnline(
      lastKnownOnline: _isOnlineAvailable,
    );

    if (_disposed) return (OcrResult.empty, false);

    _isCheckingConnectivity = false;
    _updateConnectivityStatus(hasInternet);

    if (!hasInternet) {
      debugPrint('[OCR] Internet tidak tersedia, menggunakan PaddleOCR.');
      return readOffline();
    }

    try {
      // Internet tersedia: gunakan Gemini OCR.
      // Online memakai resolusi lebih tinggi (2048) daripada offline
      // (1280); jalur offline tidak diubah.
      final onlineBytes = await OcrPreprocessor.downscaleForOnlineOcr(bytes);
      final result = await _geminiOcrService.recognizeImage(onlineBytes);

      return (await _ocrService.processImageWithGemini(bytes, result), true);
    } catch (e) {
      // Gemini gagal: otomatis kembali ke PaddleOCR.
      debugPrint('[OCR] Gemini gagal, fallback ke PaddleOCR: $e');
      return readOffline();
    }
  }

  /// Menampilkan peringatan jika tidak ada teks yang ditemukan.
  Future<void> _showNoTextAlert({
    required String title,
    required String message,
    required bool isIndo,
    required ValueChanged<String> onAnnounce,
  }) async {
    _alertTimer?.cancel();

    _alertTitle = title;
    _alertMessage = message;

    _setStatus(ScanStatus.noTextFound);
    HapticFeedback.mediumImpact();

    final spoken = '$title. $message';

    onAnnounce(spoken);

    try {
      await _ttsService.stop();

      await _ttsService.speakAlert(
        spoken,
        languageCode: isIndo ? 'id-ID' : 'en-US',
      );
    } catch (e) {
      debugPrint('[ScanCaptureController] TTS alert gagal: $e');
    }

    _alertTimer = Timer(const Duration(seconds: 3), () {
      if (!_disposed && isNoTextAlertVisible) {
        _setStatus(ScanStatus.ready);
      }
    });
  }

  Future<void> _cleanupPickedFile(String path) async {
    try {
      await ImageCacheCleanup.delete(path);
    } catch (e) {
      debugPrint('[ScanCaptureController] Cleanup gagal: ${e.runtimeType}');
    }
  }

  void _syncFromCamera() {
    if (_disposed) return;

    _minZoom = cameraService.minZoom;
    _maxZoom = cameraService.maxZoom;
    _currentZoom = cameraService.currentZoom;
    _isFlashOn = cameraService.isFlashOn;

    if (!isProcessingOcr && !isNoTextAlertVisible) {
      _status = cameraService.status == CameraStatus.error
          ? ScanStatus.error
          : ScanStatus.ready;
    }

    _notify();
  }

  void _setStatus(ScanStatus next) {
    _status = next;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;

    cameraService.lifecycle.removeListener(_syncFromCamera);
    _hardwareKeyService.stopListening();

    _alertTimer?.cancel();
    _connectivityTimer?.cancel();
    _ocrStatusNoticeTimer?.cancel();

    _ttsService.stop();
    cameraService.dispose();
    _ocrService.dispose();

    super.dispose();
  }
}
