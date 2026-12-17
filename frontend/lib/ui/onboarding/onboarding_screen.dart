import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';
import 'package:eye_lens/ui/onboarding/widgets/onboarding_controls.dart';
import 'package:eye_lens/ui/onboarding/widgets/onboarding_slide_parts.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar pengenalan fitur EyeLens sebelum masuk ke halaman login.
///
/// Alur Startup & Auth (Langkah 3 dari 5):
/// 1. `main.dart` — muat sesi awal
/// 2. [SplashScreen] — cek sesi tersimpan
/// 3. [OnboardingScreen] *(di sini)* — pengenalan singkat fitur
/// 4. [LoginScreen] — autentikasi pengguna
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _currentPage = 0;

  void _onNextPressed(int totalPages) {
    if (_currentPage < totalPages - 1) {
      setState(() => _currentPage++);
      return;
    }
    _skipToLogin();
  }

  void _onSwipeEnd(DragEndDetails details, int totalPages) {
    final velocity = details.primaryVelocity;
    if (velocity == null) return;
    if (velocity < -150 && _currentPage < totalPages - 1) {
      setState(() => _currentPage++);
    } else if (velocity > 150 && _currentPage > 0) {
      setState(() => _currentPage--);
    }
  }

  void _skipToLogin() {
    context.navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = context.screenSize;
    final padding = context.mediaQuery.padding;
    final strings = AppStrings.of(context);
    final items = [
      OnboardingItem(
        title: strings.onbTitle1,
        subtitle: strings.onbSub1,
        buttonText: strings.next,
      ),
      OnboardingItem(
        title: strings.onbTitle2,
        subtitle: strings.onbSub2,
        buttonText: strings.next,
      ),
      OnboardingItem(
        title: strings.onbTitle3,
        subtitle: strings.onbSub3,
        buttonText: strings.start,
      ),
    ];

    return Scaffold(
      backgroundColor: AppColors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (d) => _onSwipeEnd(d, items.length),
        child: Stack(
          children: [
            Container(color: AppColors.white),
            Positioned.fill(
              child: ClipPath(
                clipper: const DiagonalSplitClipper(),
                child: Container(color: AppColors.black),
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, anim) =>
                  FadeTransition(opacity: anim, child: child),
              child: KeyedSubtree(
                key: ValueKey<int>(_currentPage),
                child: OnboardingSlideBody(
                  index: _currentPage,
                  size: size,
                  topPadding: padding.top,
                  item: items[_currentPage],
                ),
              ),
            ),
            OnboardingControls(
              currentPage: _currentPage,
              totalPages: items.length,
              skipLabel: strings.skip,
              buttonLabel: items[_currentPage].buttonText,
              topPadding: padding.top,
              bottomPadding: padding.bottom,
              onSkip: _skipToLogin,
              onNext: () => _onNextPressed(items.length),
            ),
          ],
        ),
      ),
    );
  }
}
