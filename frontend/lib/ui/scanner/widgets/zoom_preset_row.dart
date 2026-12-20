import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';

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

  static const Color activeColor = Color(0xFFFACC15);
  static const double buttonSize = 50;

  const ZoomPresetRow({
    super.key,
    required this.currentZoom,
    required this.minZoom,
    required this.maxZoom,
    required this.onZoomSelected,
    required this.strings,
  });

  /// Membangun maksimal 4 preset dari rentang zoom yang tersedia.
  static List<double> buildPresets({
    required double minZoom,
    required double maxZoom,
  }) {
    const candidates = <double>[0.5, 1.0, 2.0, 5.0, 10.0];
    final safeMin = minZoom > 0 ? minZoom : 1.0;
    final safeMax = maxZoom >= safeMin ? maxZoom : safeMin;

    var presets = candidates
        .where((z) => z >= safeMin - 0.01 && z <= safeMax + 0.01)
        .toList();
    if (presets.isEmpty) {
      presets = [safeMin];
    }
    if (safeMin < 0.99 && !presets.any((z) => (z - 0.5).abs() < 0.01)) {
      // Perangkat dengan minZoom di antara 0,5x dan 1x tetap mendapat tombol
      // terendah yang benar-benar didukung.
      presets = [safeMin, ...presets];
    }
    if (presets.length > 4) {
      // Utamakan preset terendah (0,5x, 1x, 2x, ...) saat perangkat mendukung
      // banyak preset, sesuai gaya kamera iPhone.
      presets = presets.sublist(0, 4);
    }
    return presets;
  }

  @override
  Widget build(BuildContext context) {
    final presets = buildPresets(minZoom: minZoom, maxZoom: maxZoom);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < presets.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          _ZoomPresetButton(
            zoom: presets[i],
            isActive: (currentZoom - presets[i]).abs() <= 0.05,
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
