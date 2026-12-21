/// Policy daftar preset perbesaran kamera berdasarkan rentang zoom perangkat.
///
/// Preset hanya menawarkan nilai yang didukung hardware (mis. 0,5x hanya
/// muncul jika `minZoom` perangkat memang mencapai 0,5x).
class ZoomPresetPolicy {
  const ZoomPresetPolicy._();

  static const List<double> candidates = [0.5, 1.0, 2.0, 5.0, 10.0];
  static const int maxPresets = 4;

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
    if (safeMin < 0.99 && !presets.any((z) => (z - 0.5).abs() < _epsilon)) {
      // Perangkat dengan minZoom di antara 0,5x dan 1x tetap mendapat tombol
      // terendah yang benar-benar didukung.
      presets = [safeMin, ...presets];
    }
    if (presets.length > maxPresets) {
      // Utamakan preset terendah (0,5x, 1x, 2x, ...) saat perangkat mendukung
      // banyak preset, sesuai gaya kamera iPhone.
      presets = presets.sublist(0, maxPresets);
    }
    return presets;
  }

  /// Apakah [preset] dianggap sedang aktif untuk [currentZoom].
  static bool isActive({required double currentZoom, required double preset}) =>
      (currentZoom - preset).abs() <= _activeTolerance;
}
