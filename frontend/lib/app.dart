import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_routes.dart';
import 'package:eye_lens/config/app_theme.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/onboarding/splash_screen.dart';

class EyeLensApp extends StatefulWidget {
  const EyeLensApp({super.key});

  @override
  State<EyeLensApp> createState() => _EyeLensAppState();
}

class _EyeLensAppState extends State<EyeLensApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  AuthProvider? _auth;
  bool _wasExpired = false;

  @override
  void initState() {
    super.initState();
    try {
      _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    } on ProviderNotFoundException {
      // Tes widget boleh memasang aplikasi tanpa AuthProvider.
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }

  /// Sesi ditolak server: kembali ke login agar data baru tidak tersimpan
  /// tanpa pemilik lalu terbawa ke akun berikutnya.
  void _onAuthChanged() {
    final expired = _auth!.sessionExpired;
    if (expired && !_wasExpired) {
      _navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const LoginScreen(sessionExpired: true),
        ),
        (_) => false,
      );
    }
    _wasExpired = expired;
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<DisplayPreferencesProvider>();
    final languageProvider = context.watch<LanguageProvider>();

    return MaterialApp(
      title: 'Eye Lens',
      debugShowCheckedModeBanner: false,
      locale: languageProvider.locale,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeProvider.themeMode,
      navigatorKey: _navigatorKey,
      navigatorObservers: [routeObserver],
      builder: (context, child) {
        // Support system Big Font up to 2.5x with a 1.0x floor to avoid overflow.
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: mediaQuery.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: 2.5,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const SplashScreen(),
    );
  }
}
