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
    return Stack(
      children: [
        OnboardingTopGraphic(index: index, size: size, topPadding: topPadding),
        Positioned(
          right: 16,
          width: (size.width * 0.66).clamp(0.0, 560.0),
          top: size.height * 0.52,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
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
                item.subtitle,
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
