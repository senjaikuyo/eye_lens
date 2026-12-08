import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/features/onboarding/screen/widgets/onboarding_slide_parts.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/auth/screen/login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _currentPage = 0;

  void _onNextPressed(int totalPages) {
    if (_currentPage < totalPages - 1) {
      setState(() {
        _currentPage++;
      });
    } else {
      _skipToLogin();
    }
  }

  void _skipToLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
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
        onHorizontalDragEnd: (details) {
          if (details.primaryVelocity != null) {
            if (details.primaryVelocity! < -150) {
              // Swipe left -> Next
              if (_currentPage < items.length - 1) {
                setState(() => _currentPage++);
              }
            } else if (details.primaryVelocity! > 150) {
              // Swipe right -> Prev
              if (_currentPage > 0) {
                setState(() => _currentPage--);
              }
            }
          }
        },
        child: Stack(
          children: [
            // White background base
            Container(color: AppColors.white),

            // Diagonal black split (shared across pages for smooth visual continuity)
            Positioned.fill(
              child: ClipPath(
                clipper: const DiagonalSplitClipper(),
                child: Container(color: AppColors.black),
              ),
            ),

            // AnimatedSwitcher for pure fade transition between onboarding pages
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, animation) {
                return FadeTransition(opacity: animation, child: child);
              },
              child: KeyedSubtree(
                key: ValueKey<int>(_currentPage),
                child: _buildPageContent(_currentPage, size, topPadding, items),
              ),
            ),

            // Skip button on top-right (only on slide 1 and 2)
            if (_currentPage < items.length - 1)
              Positioned(
                top: topPadding + 10,
                right: 18,
                child: TextButton(
                  onPressed: _skipToLogin,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    strings.skip,
                    style: const TextStyle(
                      color: AppColors.black,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),

            // Bottom-right controls (Button + Indicator centered underneath)
            Positioned(
              right: 22,
              bottom: bottomPadding + 20,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Next / Start Button
                  Material(
                    color: AppColors.buttonGrey,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: () => _onNextPressed(items.length),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 100,
                          minHeight: 42,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          items[_currentPage].buttonText,
                          style: const TextStyle(
                            color: AppColors.black,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Indicator dots centered under button
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(
                      items.length,
                      (dotIndex) => AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        width: _currentPage == dotIndex ? 18 : 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(2.5),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageContent(
    int index,
    Size size,
    double topPadding,
    List<OnboardingItem> items,
  ) {
    return Stack(
      children: [
        // Top graphic area (inside upper white section)
        OnboardingTopGraphic(index: index, size: size, topPadding: topPadding),

        // Bottom text area (right-anchored in the black section, matching Figma
        // center ~64%). Width is capped so lines stay readable on wide windows.
        Positioned(
          right: 16,
          width: (size.width * 0.66).clamp(0.0, 560.0),
          top: size.height * 0.52,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                items[index].title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                items[index].subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
