import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/home/home_screen.dart';
import 'package:eye_lens/ui/onboarding/onboarding_screen.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar pembuka dengan animasi logo lalu mengarahkan pengguna sesuai sesi.
///
/// Alur Startup & Auth (Langkah 2 dari 5):
/// 1. `main.dart` — muat sesi awal via [AuthProvider]
/// 2. [SplashScreen] *(di sini)* — cek sesi tersimpan
/// 3. [HomeScreen] (jika sudah login) atau [OnboardingScreen] / [LoginScreen]
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeIn));
    _scaleAnimation = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _controller.forward();
    _timer = Timer(const Duration(milliseconds: 2500), _navigateNext);
  }

  void _navigateNext() {
    if (!mounted) return;
    final destination = _hasStoredSession()
        ? const HomeScreen()
        : const OnboardingScreen();
    context.navigator.pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => destination,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );
  }

  bool _hasStoredSession() {
    try {
      return Provider.of<AuthProvider>(context, listen: false).isAuthenticated;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    return Scaffold(
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, child) => FadeTransition(
            opacity: _fadeAnimation,
            child: ScaleTransition(scale: _scaleAnimation, child: child),
          ),
          child: Image.asset(
            'assets/images/logo.png',
            width: 140,
            color: isDark ? Colors.white : null,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
