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

/// Status siklus kerja layar pemindaian kamera & OCR.
enum ScanStatus { initializing, ready, processingOcr, noTextFound, error }

/// Hasil sukses pemindaian dari kamera atau galeri.
class ScanCaptureSuccess {
  final String text;
  final String source;
  final Uint8List? imageBytes;
  final OcrResult? ocrResult;

  const ScanCaptureSuccess({
    required this.text,
    required this.source,
    required this.imageBytes,
    required this.ocrResult,
  });
}

/// Controller alur pemindaian kamera & galeri:
/// ambil foto -> cek blur/dimensi -> jalankan [OcrService] -> validasi teks.
///
/// Alur Scan & OCR (Langkah 1 dari 4):
/// 1. [ScanningScreen] / [ScanCaptureController] *(di sini)* — kamera & capture
/// 2. [OcrService] — preprocessing, orientasi, & pembacaan teks
/// 3. [HistoryProvider] — simpan riwayat ke SQLite
/// 4. [SpeechScreen] — tampilkan teks & bacakan lewat TTS
class ScanCaptureController extends ChangeNotifier {
  final CameraService cameraService = CameraService();
  final OcrService _ocrService = OcrService();
  final ImagePicker _imagePicker = ImagePicker();
  final HardwareKeyService _hardwareKeyService = HardwareKeyService();
  final TtsService _ttsService = TtsService();
  final GalleryThumbnailService _galleryThumbnailService;

  ScanCaptureController({GalleryThumbnailService? galleryThumbnailService})
    : _galleryThumbnailService =
          galleryThumbnailService ?? GalleryThumbnailService.instance;

  ScanStatus _status = ScanStatus.initializing;
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 10.0;
  bool _isFlashOn = false;
  String _alertTitle = '';
  String _alertMessage = '';
  Timer? _alertTimer;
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
  Uint8List? get galleryThumbnail => _galleryThumbnail;
  bool get isGalleryThumbnailLoading => _isGalleryThumbnailLoading;

  Future<void> initialize({required VoidCallback onHardwareCapture}) async {
    cameraService.lifecycle.addListener(_syncFromCamera);
    _hardwareKeyService.startListening(() {
      if (!_disposed && !isProcessingOcr && cameraService.isInitialized) {
        onHardwareCapture();
      }
    });
    final ok = await cameraService.initialize();
    if (_disposed) return;
    if (ok) {
      _syncFromCamera();
      unawaited(_ocrService.prewarm());
    }
    // Diminta setelah inisialisasi kamera agar dialog izin tidak bertumpuk.
    unawaited(refreshGalleryThumbnail(requestPermission: true));
  }

  /// Memuat ulang thumbnail foto terbaru dari galeri tanpa mengganggu kamera.
  Future<void> refreshGalleryThumbnail({bool requestPermission = false}) async {
    if (_disposed) return;
    // Jangan ganggu permintaan izin yang sedang berjalan (mis. saat dialog
    // izin memicu lifecycle resumed) dengan refresh tanpa izin.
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

  Future<ScanCaptureSuccess?> captureFromCamera({
    required AppStrings strings,
    required ValueChanged<String> onAnnounce,
  }) async {
    if (isProcessingOcr) return null;
    if (!cameraService.isInitialized) {
      return const ScanCaptureSuccess(
        text: 'yesterday\ntoday\ntomorrow',
        source: 'kamera',
        imageBytes: null,
        ocrResult: null,
      );
    }

    dismissNoTextAlert();
    HapticFeedback.mediumImpact();
    _setStatus(ScanStatus.processingOcr);

    try {
      final bytes = await cameraService.captureFrameToRAM();
      if (_disposed || bytes == null) {
        _setStatus(ScanStatus.ready);
        return null;
      }

      final stopFuture = cameraService.stop();
      final ocrResult = await _ocrService.processImageWithCoordinates(
        bytes,
        captureMetadata: cameraService.lastCaptureMetadata,
      );
      await stopFuture;

      return await _validateOrAlert(
        ocrResult: ocrResult,
        bytes: bytes,
        source: 'kamera',
        strings: strings,
        onAnnounce: onAnnounce,
      );
    } catch (e) {
      debugPrint('[ScanCaptureController] Tangkap & OCR gagal: $e');
      if (!_disposed) cameraService.start();
      _setStatus(ScanStatus.ready);
      return null;
    }
  }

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
      final original = await picked.readAsBytes();
      final size = await ImageDimensionHelper.getImageSize(original);
      final bytes = await ImageBlurDetector.boundGalleryImage(original);
      final ocrResult = await _ocrService.processImageWithCoordinates(
        bytes,
        captureMetadata: {
          'source': 'gallery',
          'originalWidth': size.width,
          'originalHeight': size.height,
          'resizedForMemoryBudget': !identical(original, bytes),
        },
      );

      return await _validateOrAlert(
        ocrResult: ocrResult,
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

  /// Menyimpan hasil pemindaian beserta foto lokalnya secara best-effort.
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

  Future<ScanCaptureSuccess?> _validateOrAlert({
    required OcrResult ocrResult,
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
    );
  }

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
      if (!_disposed && isNoTextAlertVisible) _setStatus(ScanStatus.ready);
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
    _ttsService.stop();
    cameraService.dispose();
    _ocrService.dispose();
    super.dispose();
  }
}
