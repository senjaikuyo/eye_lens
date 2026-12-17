import 'package:flutter/material.dart';

/// Tombol pemilih kecepatan pemutaran audio berbentuk lingkaran pada bilah pemutar.
class AudioSpeedSelector extends StatelessWidget {
  final double speed;
  final VoidCallback onSpeedTap;

  const AudioSpeedSelector({
    super.key,
    required this.speed,
    required this.onSpeedTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onSpeedTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${speed == 1.0 ? '1' : speed.toString()}x',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
      ),
    );
  }
}
