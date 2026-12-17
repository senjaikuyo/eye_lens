import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/main.dart';
import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/history/logic/history_provider.dart';
import 'package:eye_lens/core/services/database_helper.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/core/services/riwayat_photo_store.dart';
import 'package:eye_lens/features/camera/logic/camera_lifecycle_manager.dart';
import 'package:eye_lens/features/camera/logic/camera_service.dart';
import 'package:eye_lens/features/camera/logic/scan_diagnostic_helper.dart';
import 'package:eye_lens/core/services/hardware_key_service.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';
import 'package:eye_lens/features/camera/logic/image_blur_detector.dart';
import 'package:eye_lens/core/services/image_cache_cleanup.dart';
import 'package:eye_lens/features/ocr/correction/ocr_text_validator.dart';
import 'package:eye_lens/features/speech/logic/tts_service.dart';
import 'package:eye_lens/features/image_area/screen/zoom_ruler.dart';
import 'package:eye_lens/core/utils/image_dimension_helper.dart';
import 'package:eye_lens/features/speech/screen/speech_screen.dart';
import 'package:eye_lens/features/camera/screen/widgets/camera_viewfinder.dart';
import 'package:eye_lens/features/camera/screen/widgets/no_text_alert_banner.dart';
import 'package:eye_lens/features/camera/screen/widgets/ocr_processing_overlay.dart';
import 'package:eye_lens/features/camera/screen/widgets/scan_bottom_bar.dart';
import 'package:eye_lens/features/camera/screen/widgets/scan_top_bar.dart';
import 'package:eye_lens/features/image_area/screen/zoom_pill_indicator.dart';

class ScanningScreen extends StatefulWidget {
  const ScanningScreen({super.key});

  @override
  State<ScanningScreen> createState() => _ScanningScreenState();
}

class _ScanningScreenState extends State<ScanningScreen>
    with RouteAware, WidgetsBindingObserver {
  final CameraService _cameraService = CameraService();
  final OcrService _ocrService = OcrService();
  final ImagePicker _imagePicker = ImagePicker();
  final HardwareKeyService _hardwareKeyService = HardwareKeyService();
  final TtsService _ttsService = TtsService();

  bool _isSubscribedToRouteObserver = false;
  bool _isFlashOn = false;
  double _currentZoom = 1.0;
  bool _isProcessingOcr = false;

  bool _isNoTextAlertVisible = false;
  String _noTextTitle = '';
  String _noTextMessage = '';
  Timer? _noTextAlertTimer;

  double _minZoom = 1.0;
  double _maxZoom = 10.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cameraService.lifecycle.addListener(_onCameraLifecycleChanged);

    _initCamera();
    _hardwareKeyService.startListening(() {
      if (mounted && !_isProcessingOcr && _cameraService.isInitialized) {
        _onCapturePressed();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isSubscribedToRouteObserver) {
      final route = ModalRoute.of(context);
      if (route is PageRoute) {
        routeObserver.subscribe(this, route);
        _isSubscribedToRouteObserver = true;
      }
    }
  }

  @override
  void didPushNext() {
    // Saat berpindah rute ke halaman lain (misal SpeechScreen), matikan kamera sepenuhnya
    _cameraService.stop();
  }

  @override
  void didPopNext() {
    // Saat kembali ke ScanningScreen dari halaman lain, nyalakan kamera kembali
    _cameraService.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Saat aplikasi berada di background / lockscreen, lepaskan hardware kamera
      _cameraService.stop();
    } else if (state == AppLifecycleState.resumed) {
      // Hanya nyalakan kamera jika ScanningScreen adalah rute teratas yang sedang aktif
      // dan tidak sedang memproses OCR / import galeri.
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? false;
      if (isCurrentRoute && !_isProcessingOcr) {
        _cameraService.start();
      }
    }
  }

  void _onCameraLifecycleChanged() {
    if (!mounted) return;
    setState(() {
      _minZoom = _cameraService.minZoom;
      _maxZoom = _cameraService.maxZoom;
      _currentZoom = _cameraService.currentZoom;
      _isFlashOn = _cameraService.isFlashOn;
    });
  }

  Future<void> _initCamera() async {
    final success = await _cameraService.initialize();
    if (success && mounted) {
      setState(() {
        _minZoom = _cameraService.minZoom;
        _maxZoom = _cameraService.maxZoom;
        _currentZoom = _cameraService.currentZoom;
      });
      // Prewarm model OCR di background setelah kamera tampil agar scan
      // pertama tidak menunggu cold-start model ONNX.
      unawaited(_ocrService.prewarm());
    }
  }

  @override
  void dispose() {
    if (_isSubscribedToRouteObserver) {
      routeObserver.unsubscribe(this);
    }
    WidgetsBinding.instance.removeObserver(this);
    _cameraService.lifecycle.removeListener(_onCameraLifecycleChanged);

    _hardwareKeyService.stopListening();
    _noTextAlertTimer?.cancel();
    _ttsService.stop();
    _cameraService.dispose();
    _ocrService.dispose();
    super.dispose();
  }

  Future<void> _showNoTextAlert({
    required String title,
    required String message,
  }) async {
    _noTextAlertTimer?.cancel();
    if (!mounted) return;

    setState(() {
      _noTextTitle = title;
      _noTextMessage = message;
      _isNoTextAlertVisible = true;
    });

    HapticFeedback.mediumImpact();

    final isIndo = AppStrings.of(context, listen: false).isIndonesian;
    final fullSpokenText = '$title. $message';

    SemanticsService.sendAnnouncement(
      View.of(context),
      fullSpokenText,
      TextDirection.ltr,
    );

    try {
      await _ttsService.stop();
      await _ttsService.speakAlert(
        fullSpokenText,
        languageCode: isIndo ? 'id-ID' : 'en-US',
      );
    } catch (e) {
      debugPrint('[ScanningScreen] TTS no-text alert failed: $e');
    }

    _noTextAlertTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _isNoTextAlertVisible = false;
        });
      }
    });
  }

  void _dismissNoTextAlert() {
    _noTextAlertTimer?.cancel();
    if (_isNoTextAlertVisible && mounted) {
      setState(() {
        _isNoTextAlertVisible = false;
      });
    }
  }

  /// Menyimpan riwayat baru beserta foto hasil pindainya.
  ///
  /// Foto disimpan best-effort: bila kompresi/penyimpanan foto gagal, riwayat
  /// tetap tersimpan tanpa foto (kartu riwayat memakai ikon sumber).
  Future<void> _persistScanResult({
    required String text,
    required String sumber,
    required Uint8List bytes,
  }) async {
    if (!mounted) return;
    final historyProvider = context.read<HistoryProvider>();
    final clientUuid = DatabaseHelper.newClientUuid();
    final fotoPath = await RiwayatPhotoStore.instance.savePhoto(
      bytes,
      clientUuid: clientUuid,
    );
    final saved = await historyProvider.addRiwayat(
      text: text,
      sumber: sumber,
      clientUuid: clientUuid,
      fotoPath: fotoPath,
    );
    if (saved == null && fotoPath != null) {
      await RiwayatPhotoStore.instance.deletePhoto(fotoPath);
    }
  }

  void _updateZoom(double newZoom) {
    final clamped = newZoom.clamp(_minZoom, _maxZoom);
    if ((clamped - _currentZoom).abs() > 0.01) {
      setState(() {
        _currentZoom = clamped;
      });
      _cameraService.setZoom(clamped);
    }
  }

  Future<void> _onCapturePressed() async {
    if (_isProcessingOcr || !_cameraService.isInitialized) return;

    _dismissNoTextAlert();
    HapticFeedback.mediumImpact();

    if (_cameraService.isInitialized) {
      setState(() {
        _isProcessingOcr = true;
      });

      try {
        final bytes = await _cameraService.captureFrameToRAM();
        if (!mounted) return;
        if (bytes == null) {
          setState(() {
            _isProcessingOcr = false;
          });
          return;
        }

        // Matikan sensor kamera secara paralel dengan OCR agar tidak
        // menambah waktu tunggu, lalu tunggu selesai sebelum lanjut.
        final stopFuture = _cameraService.stop();

        final ocrResult = await _ocrService.processImageWithCoordinates(
          bytes,
          captureMetadata: _cameraService.lastCaptureMetadata,
        );
        await stopFuture;
        final check = OcrTextValidator.validateResult(ocrResult);

        if (!mounted) return;

        if (!check.hasText) {
          setState(() {
            _isProcessingOcr = false;
          });
          // Hidupkan kamera kembali karena masih berada di ScanningScreen
          _cameraService.start();
          final strings = AppStrings.of(context, listen: false);
          await _showNoTextAlert(
            title: check.getAlertTitle(strings),
            message: check.getAlertInstruction(strings),
          );
        } else {
          final finalText = check.text;

          if (mounted) {
            // Simpan hasil pemindaian beserta fotonya langsung ke penyimpanan lokal
            await _persistScanResult(
              text: finalText,
              sumber: 'kamera',
              bytes: bytes,
            );

            if (!mounted) return;

            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => SpeechScreen(
                  text: finalText,
                  hasImage: true,
                  imageBytes: bytes, // Mengirim citra foto asli
                  ocrResult: ocrResult,
                ),
              ),
            );

            // K0: tampilkan tombol salin log diagnostik (hanya build debug).
            _maybeShowDiagnosticSnackBar(ocrResult);
          }
        }
      } catch (e) {
        debugPrint('[ScanningScreen] Tangkap & OCR gagal: $e');
        if (mounted) {
          _cameraService.start();
        }
      } finally {
        if (mounted) {
          setState(() {
            _isProcessingOcr = false;
          });
        }
      }
    } else {
      // Alur fallback / simulasi (misal di simulator tanpa sensor kamera)
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => const SpeechScreen(
            text: 'yesterday\ntoday\ntomorrow',
            hasImage: false,
            imageBytes: null,
          ),
        ),
      );
    }
  }

  Future<void> _onGalleryPressed() async {
    if (_isProcessingOcr) return;

    _dismissNoTextAlert();
    HapticFeedback.selectionClick();

    // Hentikan kamera saat pengguna membuka pemilih gambar galeri
    await _cameraService.stop();

    XFile? pickedFile;
    try {
      pickedFile = await _imagePicker.pickImage(source: ImageSource.gallery);

      if (pickedFile == null || !mounted) {
        // Jika pengguna batal memilih dari galeri, nyalakan kembali kamera
        _cameraService.start();
        return;
      }

      setState(() {
        _isProcessingOcr = true;
      });

      // Picker returns an app-cache copy, not the original gallery asset.
      final original = await pickedFile.readAsBytes();
      final originalSize = await ImageDimensionHelper.getImageSize(original);
      final bytes = await ImageBlurDetector.boundGalleryImage(original);
      final ocrResult = await _ocrService.processImageWithCoordinates(
        bytes,
        captureMetadata: {
          'source': 'gallery',
          'originalWidth': originalSize.width,
          'originalHeight': originalSize.height,
          'resizedForMemoryBudget': !identical(original, bytes),
        },
      );
      final check = OcrTextValidator.validateResult(ocrResult);

      if (!mounted) return;

      if (!check.hasText) {
        setState(() {
          _isProcessingOcr = false;
        });
        // Nyalakan kembali kamera karena pemindaian galeri tidak menghasilkan teks
        _cameraService.start();
        final strings = AppStrings.of(context, listen: false);
        await _showNoTextAlert(
          title: check.getAlertTitle(strings),
          message: check.getAlertInstruction(strings),
        );
      } else {
        final extractedText = check.text;

        // Simpan hasil pemindaian galeri beserta fotonya langsung ke penyimpanan lokal
        await _persistScanResult(
          text: extractedText,
          sumber: 'galeri',
          bytes: bytes,
        );

        if (!mounted) return;

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => SpeechScreen(
              text: extractedText,
              hasImage: true,
              imageBytes: bytes,
              ocrResult: ocrResult,
            ),
          ),
        );

        // K0: tampilkan tombol salin log diagnostik (hanya build debug).
        _maybeShowDiagnosticSnackBar(ocrResult);
      }
    } catch (e) {
      debugPrint('[ScanningScreen] Ambil gambar galeri gagal: $e');
      if (mounted) {
        _cameraService.start();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.of(context).isIndonesian
                  ? 'Gagal memuat gambar dari galeri.'
                  : 'Failed to pick image from gallery.',
              style: const TextStyle(fontSize: 18),
            ),
            backgroundColor: AppColors.black,
          ),
        );
      }
    } finally {
      if (pickedFile != null) {
        try {
          await ImageCacheCleanup.delete(pickedFile.path);
        } catch (e) {
          debugPrint(
            '[ScanningScreen] Gallery cache cleanup failed: ${e.runtimeType}',
          );
        }
      }
      if (mounted) {
        setState(() {
          _isProcessingOcr = false;
        });
      }
    }
  }

  void _maybeShowDiagnosticSnackBar(OcrResult ocrResult) {
    ScanDiagnosticHelper.maybeShowDiagnosticSnackBar(context, ocrResult);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final strings = AppStrings.of(context);
    final themeProvider = context.watch<DisplayPreferencesProvider>();
    final isDark = themeProvider.isDark(context);

    final isCameraStarting = _cameraService.status == CameraStatus.starting;
    final isCameraError = _cameraService.status == CameraStatus.error;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Viewfinder Kamera dengan gesture pinch & swipe zoom, loading, dan error banner
          CameraViewfinder(
            cameraService: _cameraService,
            currentZoom: _currentZoom,
            onZoomChanged: _updateZoom,
            size: size,
            isInitializing: isCameraStarting,
            errorMessage: isCameraError ? strings.cameraInitError : null,
            initializingText: strings.cameraInitializing,
            retryText: strings.retry,
            onRetry: () => _cameraService.start(),
          ),

          // 2. Top Action Bar: Flash, History, dan Popup Menu
          ScanTopBar(
            topPadding: topPadding,
            isFlashOn: _isFlashOn,
            onToggleFlash: () async {
              final status = await _cameraService.toggleFlash();
              if (!mounted) return;
              setState(() {
                _isFlashOn = status;
              });
            },
            isDark: isDark,
            strings: strings,
          ),

          // 3. Slider Zoom Vertikal di Kanan Tengah
          Positioned(
            right: 0,
            top: (size.height - 190) / 2,
            child: ZoomRuler(
              currentZoom: _currentZoom,
              minZoom: _minZoom,
              maxZoom: _maxZoom,
              onZoomChanged: _updateZoom,
            ),
          ),

          // 4. Indikator Nilai Zoom di Tengah Bawah
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomPadding + 180,
            child: ZoomPillIndicator(
              currentZoom: _currentZoom,
              onTap: () => _updateZoom(1.0),
            ),
          ),

          // 5. Floating No-Text Alert Banner di atas tombol rana
          NoTextAlertBanner(
            isVisible: _isNoTextAlertVisible,
            bottomPadding: bottomPadding,
            title: _noTextTitle,
            message: _noTextMessage,
            onClose: _dismissNoTextAlert,
            closeLabel: strings.close,
          ),

          // 6. Bottom Controls: Galeri & Shutter
          ScanBottomBar(
            bottomPadding: bottomPadding,
            galleryText: strings.gallery,
            onGalleryPressed: _onGalleryPressed,
            onCapturePressed: _onCapturePressed,
            isProcessing: _isProcessingOcr,
            isReady: _cameraService.isInitialized,
          ),

          // 7. OCR Processing Overlay
          if (_isProcessingOcr) OcrProcessingOverlay(strings: strings),
        ],
      ),
    );
  }
}
