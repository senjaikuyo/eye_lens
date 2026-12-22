/// Policy daftar preset perbesaran kamera berdasarkan rentang zoom perangkat.
///
/// Maksimal tiga tombol dan selalu mulai dari 1x: tanpa 0,5x dan tanpa
/// 10x. Preset yang tidak didukung hardware tidak ditampilkan; zoom cubit
/// manual tetap bebas sampai batas perangkat.
class ZoomPresetPolicy {
  const ZoomPresetPolicy._();

  static const List<double> candidates = [1.0, 2.0, 5.0];
  static const int maxPresets = 3;

  static const double _epsilon = 0.01;
  static const double _activeTolerance = 0.05;

  /// Membangun maksimal [maxPresets] preset dari rentang zoom yang tersedia.
  static List<double> buildPresets({
    required double minZoom,
    required double maxZoom,
  }) {
    final safeMin = minZoom > 0 ? minZoom : 1.0;
    final safeMax = maxZoom >= safeMin ? maxZoom : safeMin;

    var presets = candidates
        .where((z) => z >= safeMin - _epsilon && z <= safeMax + _epsilon)
        .toList();
    if (presets.isEmpty) {
      presets = [safeMin];
    }
    if (presets.length > maxPresets) {
      // Utamakan preset terendah (1x, 2x, 5x) saat perangkat mendukung
      // banyak preset.
      presets = presets.sublist(0, maxPresets);
    }
    return presets;
  }

  /// Apakah [preset] dianggap sedang aktif untuk [currentZoom].
  static bool isActive({required double currentZoom, required double preset}) =>
      (currentZoom - preset).abs() <= _activeTolerance;
}
