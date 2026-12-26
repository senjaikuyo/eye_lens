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

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _ctrl = ScanCaptureController(
      settingsProvider: context.read<SettingsProvider>(),
    );

    _ctrl.initialize(onHardwareCapture: _onCapture);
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

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.black,
    body: ListenableBuilder(
      listenable: _ctrl,
      builder: (_, _) => ScannerOverlayStack(
        controller: _ctrl,
        strings: AppStrings.of(context),
        isDark: context.watch<DisplayPreferencesProvider>().isDark(context),
        onCapture: _onCapture,
        onGallery: _onGallery,
      ),
    ),
  );
}
