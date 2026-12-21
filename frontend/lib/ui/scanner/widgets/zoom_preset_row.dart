import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/camera/zoom_preset_policy.dart';

/// Deretan tombol bulat preset perbesaran kamera (gaya kamera iPhone).
///
/// Preset dibangkitkan dari rentang zoom perangkat agar tidak menawarkan nilai
/// yang tidak didukung hardware (mis. 0,5x hanya muncul jika tersedia).
class ZoomPresetRow extends StatelessWidget {
  final double currentZoom;
  final double minZoom;
  final double maxZoom;
  final ValueChanged<double> onZoomSelected;
  final AppStrings strings;

  static const Color activeColor = AppColors.accentYellow;
  static const double buttonSize = 50;

  const ZoomPresetRow({
    super.key,
    required this.currentZoom,
    required this.minZoom,
    required this.maxZoom,
    required this.onZoomSelected,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final presets = ZoomPresetPolicy.buildPresets(
      minZoom: minZoom,
      maxZoom: maxZoom,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < presets.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          _ZoomPresetButton(
            zoom: presets[i],
            isActive: ZoomPresetPolicy.isActive(
              currentZoom: currentZoom,
              preset: presets[i],
            ),
            label: strings.zoomPresetLabel(presets[i]),
            semanticsLabel: strings.zoomLevelSemantics(
              strings.zoomPresetLabel(presets[i]),
            ),
            onTap: () => onZoomSelected(presets[i]),
          ),
        ],
      ],
    );
  }
}

class _ZoomPresetButton extends StatelessWidget {
  final double zoom;
  final bool isActive;
  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;

  const _ZoomPresetButton({
    required this.zoom,
    required this.isActive,
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isActive,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('zoom_preset_${zoom.toStringAsFixed(1)}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: ZoomPresetRow.buttonSize,
          height: ZoomPresetRow.buttonSize,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: isActive ? 0.5 : 0.32),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: isActive ? ZoomPresetRow.activeColor : Colors.white,
                fontSize: 17,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
