import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';

class OnboardingItem {
  final String title;
  final String subtitle;
  final String buttonText;

  const OnboardingItem({
    required this.title,
    required this.subtitle,
    required this.buttonText,
  });
}

class DiagonalSplitClipper extends CustomClipper<Path> {
  const DiagonalSplitClipper();

  @override
  Path getClip(Size size) {
    final path = Path();
    path.moveTo(0, size.height * 0.607);
    path.lineTo(size.width, size.height * 0.122);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class OnboardingTopGraphic extends StatelessWidget {
  final int index;
  final Size size;
  final double topPadding;

  const OnboardingTopGraphic({
    super.key,
    required this.index,
    required this.size,
    required this.topPadding,
  });

  double _diagonalY(double x) {
    final safeWidth = size.width <= 0 ? 1.0 : size.width;
    return size.height * (0.607 - 0.485 * (x / safeWidth));
  }

  @override
  Widget build(BuildContext context) {
    final logoHeaderTop = topPadding + 14;
    if (index == 0) {
      // Keep the logo fully inside the white area above the diagonal, whatever
      // the window aspect ratio is. The diagonal runs from 60.7% height at the
      // left edge to 12.2% at the right edge.
      const double logoAspect = 1.013;
      const double logoPadding = 24;
      final double logoLeft = size.width * 0.10;
      final double logoTop = topPadding + 28;
      final double diagonalSlope = size.height * 0.485 / size.width;
      final double widthFittingAboveDiagonal =
          (size.height * 0.607 -
              diagonalSlope * logoLeft -
              logoPadding -
              logoTop) /
          (logoAspect + diagonalSlope);
      final double logoWidth = math
          .min(size.width * 0.42, widthFittingAboveDiagonal)
          .clamp(96.0, 360.0);

      return Stack(
        children: [
          Positioned(
            top: logoTop,
            left: logoLeft,
            child: Image.asset(
              'assets/images/logo.png',
              width: logoWidth,
              fit: BoxFit.contain,
            ),
          ),
        ],
      );
    }
    if (index == 1) {
      final double magnifierWidth = math
          .min(size.width * 0.24, size.height * 0.14)
          .clamp(64.0, 140.0);
      final double magnifierLeft = size.width * 0.28;
      final double maxTop =
          _diagonalY(magnifierLeft + magnifierWidth) - magnifierWidth - 12;
      final double magnifierTop = math
          .min(topPadding + size.height * 0.12, maxTop)
          .clamp(logoHeaderTop + 44, math.max(logoHeaderTop + 44, maxTop));

      return Stack(
        children: [
          Positioned(
            top: logoHeaderTop,
            left: 20,
            child: Image.asset(
              'assets/images/logo_horizontal.png',
              width: 105,
              height: 32,
              fit: BoxFit.contain,
            ),
          ),
          Positioned(
            top: magnifierTop,
            left: magnifierLeft,
            child: Image.asset(
              'assets/images/icon_magnifier.png',
              width: magnifierWidth,
              fit: BoxFit.contain,
            ),
          ),
        ],
      );
    }

    final double textLeft = (size.width * 0.08).clamp(20.0, 48.0);
    final double textMaxWidth = (size.width * 0.56).clamp(150.0, 360.0);
    final double textFontSize = (size.width * 0.085).clamp(24.0, 38.0);
    final double textTop = logoHeaderTop + math.max(52.0, size.height * 0.075);

    return Stack(
      children: [
        Positioned(
          top: logoHeaderTop,
          left: 20,
          child: Image.asset(
            'assets/images/logo_horizontal.png',
            width: 105,
            height: 32,
            fit: BoxFit.contain,
          ),
        ),
        Positioned(
          top: textTop,
          left: textLeft,
          width: textMaxWidth,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Zoom ke\narah teks',
              textAlign: TextAlign.left,
              style: TextStyle(
                color: AppColors.black,
                fontSize: textFontSize,
                fontWeight: FontWeight.w800,
                height: 1.15,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
