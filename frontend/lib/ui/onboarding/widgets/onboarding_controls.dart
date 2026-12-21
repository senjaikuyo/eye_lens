import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/onboarding/widgets/onboarding_slide_parts.dart';

/// Konten teks + grafis satu halaman slide onboarding.
/// Dipakai oleh: [OnboardingScreen].
class OnboardingSlideBody extends StatelessWidget {
  final int index;
  final Size size;
  final double topPadding;
  final OnboardingItem item;

  const OnboardingSlideBody({
    super.key,
    required this.index,
    required this.size,
    required this.topPadding,
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final textWidth = (size.width * 0.68).clamp(200.0, 560.0);
    final titleFontSize = (size.width * 0.064).clamp(21.0, 28.0);
    final subtitleFontSize = (size.width * 0.038).clamp(13.5, 16.5);
    final textTop = (size.height * 0.46).clamp(
      topPadding + 180.0,
      size.height * 0.56,
    );

    return Stack(
      children: [
        OnboardingTopGraphic(index: index, size: size, topPadding: topPadding),
        Positioned(
          right: (size.width * 0.05).clamp(16.0, 32.0),
          width: textWidth,
          top: textTop,
          bottom: bottomPadding + 108,
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textOnDark,
                      fontSize: titleFontSize,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    item.subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textOnDark,
                      fontSize: subtitleFontSize,
                      fontWeight: FontWeight.w400,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tombol skip (atas-kanan), tombol lanjut/mulai, dan indikator titik halaman.
/// Dipakai oleh: [OnboardingScreen].
class OnboardingControls extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final String skipLabel;
  final String buttonLabel;
  final double topPadding;
  final double bottomPadding;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  const OnboardingControls({
    super.key,
    required this.currentPage,
    required this.totalPages,
    required this.skipLabel,
    required this.buttonLabel,
    required this.topPadding,
    required this.bottomPadding,
    required this.onSkip,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (currentPage < totalPages - 1)
          Positioned(
            top: topPadding + 10,
            right: 18,
            child: TextButton(
              onPressed: onSkip,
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
                skipLabel,
                style: const TextStyle(
                  color: AppColors.black,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        Positioned(
          right: 22,
          bottom: bottomPadding + 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: AppColors.buttonGrey,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: onNext,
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
                      buttonLabel,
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  totalPages,
                  (dotIndex) => AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: currentPage == dotIndex ? 18 : 5,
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
    );
  }
}
