import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_routes.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/camera/scan_diagnostic_helper.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/scanner/scan_capture_controller.dart';
import 'package:eye_lens/ui/scanner/widgets/scanner_overlay_stack.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/speech/speech_screen.dart';
import 'package:eye_lens/ui/tutorial/spotlight_dummy_scene.dart';
import 'package:eye_lens/ui/tutorial/spotlight_tutorial_overlay.dart';
import 'package:eye_lens/ui/tutorial/spotlight_tutorial_storage.dart';
import 'package:eye_lens/utils/context_extensions.dart';
import 'package:eye_lens/ui/settings/settings_provider.dart';

/// Layar utama pemindaian kamera & galeri EyeLens.
/// Alur Scan & OCR (Langkah 1/4): [ScanningScreen] *(di sini)* -> [OcrService] -> [HistoryProvider] -> [SpeechScreen].
class ScanningScreen extends StatefulWidget {
  const ScanningScreen({super.key});

  @override
  State<ScanningScreen> createState() => _ScanningScreenState();
}

class _ScanningScreenState extends State<ScanningScreen>
    with RouteAware, WidgetsBindingObserver {
  late final ScanCaptureController _ctrl;
  bool _subscribed = false;

  // Spotlight tutorial pertama kali: overlay di atas UI asli,
  // UI kamera tidak diubah. Kunci hanya penanda posisi target.
  final _tutorialStorage = SpotlightTutorialStorage();
  final _topBarKey = GlobalKey();
  final _zoomKey = GlobalKey();
  final _bottomBarKey = GlobalKey();
  final _dummyKeys = SpotlightDummyKeys();
  bool _tutorialVisible = false;
  int _tutorialStep = 0;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _ctrl = ScanCaptureController(
      settingsProvider: context.read<SettingsProvider>(),
    );

    _ctrl.initialize(onHardwareCapture: _onCapture);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await _tutorialStorage.shouldShow() && mounted) {
        setState(() => _tutorialVisible = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_subscribed) return;
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      routeObserver.subscribe(this, route);
      _subscribed = true;
    }
  }

  @override
  void didPushNext() => _ctrl.pauseCamera();

  @override
  void didPopNext() {
    _ctrl.cameraService.start();
    _ctrl.refreshGalleryThumbnail();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _ctrl.pauseCamera();
    } else if (state == AppLifecycleState.resumed) {
      _ctrl.resumeCamera(
        isCurrentRoute: ModalRoute.of(context)?.isCurrent ?? false,
      );
      _ctrl.refreshGalleryThumbnail();
    }
  }

  @override
  void dispose() {
    if (_subscribed) routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _onCapture() async {
    final res = await _ctrl.captureFromCamera(
      strings: AppStrings.of(context, listen: false),
      onAnnounce: _announce,
    );
    if (res != null) await _openResult(res);
  }

  Future<void> _onGallery() async {
    final s = AppStrings.of(context, listen: false);
    final res = await _ctrl.pickFromGallery(
      strings: s,
      onAnnounce: _announce,
      onGalleryError: () => context.showSnack(
        s.isIndonesian
            ? 'Gagal memuat gambar dari galeri.'
            : 'Failed to pick image from gallery.',
        backgroundColor: AppColors.black,
      ),
    );
    if (res != null) await _openResult(res);
  }

  Future<void> _openResult(ScanCaptureSuccess res) async {
    if (!mounted) return;
    if (res.ocrResult != null) {
      await _ctrl.persistScanResult(context.read<HistoryProvider>(), res);
      if (!mounted) return;
    }
    context.navigator.push(
      MaterialPageRoute(
        builder: (_) => SpeechScreen(
          text: res.text,
          hasImage: res.imageBytes != null,
          imageBytes: res.imageBytes,
          ocrResult: res.ocrResult,
          usedOnlineOcr: res.usedOnlineOcr,
        ),
      ),
    );
    if (res.ocrResult != null) {
      ScanDiagnosticHelper.maybeShowDiagnosticSnackBar(context, res.ocrResult!);
    }
  }

  void _announce(String t) {
    if (mounted) {
      SemanticsService.sendAnnouncement(View.of(context), t, TextDirection.ltr);
    }
  }

  List<SpotlightStep> _tutorialSteps() => [
    const SpotlightStep(
      title: 'Ini EyeLens',
      description: 'EyeLens membantu membaca tulisan dari foto, lalu membacakannya dengan suara. Untuk lansia dan low vision.',
    ),
    SpotlightStep(
      title: 'Tombol atas',
      description:
          'Flash untuk gelap, riwayat untuk hasil lama, menu untuk pengaturan.',
      targetKey: _topBarKey,
    ),
    SpotlightStep(
      title: 'Perbesar dulu',
      description: 'Ketuk 1\u00d7, 2\u00d7, atau 5\u00d7 supaya tulisan kecil lebih jelas.',
      targetKey: _zoomKey,
    ),
    SpotlightStep(
      title: 'Foto teksnya',
      description: 'Ambil dari galeri, atau ketuk tombol besar untuk memotret.',
      targetKey: _bottomBarKey,
    ),
    SpotlightStep(
      title: 'Preview gambar',
      description: 'Ini foto yang kamu ambil. Periksa tulisannya sudah jelas, lalu ketuk Lanjut untuk memilih teks.',
      targetKey: _dummyKeys.previewImage,
    ),
    SpotlightStep(
      title: 'Pilih teksnya',
      description: 'Geser bingkai ke bagian yang mau dibaca. Cubit untuk zoom.',
      targetKey: _dummyKeys.selectFrame,
    ),
    SpotlightStep(
      title: 'Pindah teks / gambar',
      description:
          'Ketuk ikon gambar untuk melihat foto. Ketuk T untuk balik ke teks.',
      targetKey: _dummyKeys.modeToggle,
    ),
    SpotlightStep(
      title: 'Hasil teksnya',
      description: 'Ini teks yang berhasil dibaca dari foto kamu.',
      targetKey: _dummyKeys.textResult,
    ),
    SpotlightStep(
      title: 'Tombol Aa',
      description:
          'Ketuk Aa untuk mengatur ukuran teks dan warna sorotan kata.',
      targetKey: _dummyKeys.appearance,
    ),
    SpotlightStep(
      title: 'Dengarkan hasilnya',
      description: 'Ketuk play untuk dibacakan. Geser slider dan atur kecepatan di 1\u00d7.',
      targetKey: _dummyKeys.player,
    ),
    const SpotlightStep(
      title: 'Tutorial selesai',
      description: 'Sekarang kamu siap memakai EyeLens. Ketuk Mulai untuk kembali ke kamera.',
    ),
  ];

  Future<void> _endTutorial() async {
    await _tutorialStorage.markSeen();
    if (mounted) {
      setState(() {
        _tutorialVisible = false;
        _tutorialStep = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.black,
    body: ListenableBuilder(
      listenable: _ctrl,
      builder: (_, _) {
        final strings = AppStrings.of(context);
        final isDark = context.watch<DisplayPreferencesProvider>().isDark(
          context,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            ScannerOverlayStack(
              controller: _ctrl,
              strings: strings,
              isDark: isDark,
              onCapture: _onCapture,
              onGallery: _onGallery,
              topBarKey: _topBarKey,
              zoomKey: _zoomKey,
              bottomBarKey: _bottomBarKey,
            ),
            if (_tutorialVisible && _tutorialStep >= 4 && _tutorialStep <= 9)
              SpotlightDummyScene(
                stepIndex: _tutorialStep,
                keys: _dummyKeys,
                strings: strings,
                isDark: isDark,
              ),
            if (_tutorialVisible)
              SpotlightTutorialOverlay(
                steps: _tutorialSteps(),
                onFinished: _endTutorial,
                onSkipped: _endTutorial,
                onStepChanged: (i) => setState(() => _tutorialStep = i),
              ),
          ],
        );
      },
    ),
  );
}
