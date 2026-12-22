import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';

/// Sakelar satu gaya di seluruh aplikasi.
///
/// Nyala: track paling tegas (hitam di terang, putih di gelap), thumb
/// kebalikannya di kanan. Mati: track abu, thumb di kiri. Thumb tidak
/// pernah sewarna dengan track.
class AppSwitch extends StatelessWidget {
  final ControlPalette palette;
  final bool value;
  final ValueChanged<bool> onChanged;

  const AppSwitch({
    super.key,
    required this.palette,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: palette.selectedBg,
      activeThumbColor: palette.selectedFg,
      inactiveTrackColor: palette.trackOff,
      inactiveThumbColor: palette.surface,
      trackOutlineColor: WidgetStatePropertyAll(palette.controlBorder),
      trackOutlineWidth: WidgetStatePropertyAll(palette.controlBorderWidth),
    );
  }
}
