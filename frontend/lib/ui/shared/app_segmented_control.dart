import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_design_tokens.dart';

/// Segmented control bersama untuk pilihan 2-3 opsi.
///
/// Segmen terpilih inversi hitam-putih lewat [ControlPalette], tanpa
/// radio. Tinggi minimum 48 agar mudah ditekan pengguna low vision.
class AppSegmentedControl<T> extends StatelessWidget {
  final ControlPalette palette;
  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onSelected;

  const AppSegmentedControl({
    super.key,
    required this.palette,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onSelected,
  }) : assert(values.length == labels.length);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.controlBorder,
          width: palette.controlBorderWidth,
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(child: _segment(values[i], labels[i])),
        ],
      ),
    );
  }

  Widget _segment(T value, String label) {
    final isSelected = value == selected;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: Material(
        color: isSelected ? palette.selectedBg : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => onSelected(value),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: isSelected ? palette.selectedFg : palette.onSurface,
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
