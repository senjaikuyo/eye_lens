import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';

/// Tombol utama satu gaya: stadium inversi hitam-putih.
class AppPrimaryButton extends StatelessWidget {
  final ControlPalette palette;
  final String label;
  final VoidCallback? onPressed;

  const AppPrimaryButton({
    super.key,
    required this.palette,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.selectedBg,
        foregroundColor: palette.selectedFg,
        disabledBackgroundColor: palette.surfaceCard,
        disabledForegroundColor: palette.muted,
        minimumSize: const Size(0, 52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}

/// Tombol kedua/batal satu gaya: stadium outline.
class AppSecondaryButton extends StatelessWidget {
  final ControlPalette palette;
  final String label;
  final VoidCallback? onPressed;

  const AppSecondaryButton({
    super.key,
    required this.palette,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.onSurface,
        side: BorderSide(
          color: palette.controlBorder,
          width: palette.controlBorderWidth + 0.5,
        ),
        minimumSize: const Size(0, 52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}

/// Tombol destruktif satu gaya: stadium merah [ControlPalette.danger].
class AppDangerButton extends StatelessWidget {
  final ControlPalette palette;
  final String label;
  final VoidCallback? onPressed;

  const AppDangerButton({
    super.key,
    required this.palette,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: palette.danger,
        foregroundColor: palette.onDanger,
        minimumSize: const Size(0, 52),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}
