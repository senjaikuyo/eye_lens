/// Menaksir total durasi dan progres pemutaran saat mesin TTS tidak memberi
/// durasi audio.///
/// `flutter_tts` hanya melaporkan posisi kata, bukan panjang audio. Karena itu
/// total durasi diproyeksikan dari rasio "detik nyata per karakter" yang
/// terukur selama pembacaan berjalan:
///
///     total ≈ (detik terpakai / karakter terbaca) × panjang teks
///
/// Sifat yang dijaga:
/// - total tidak pernah menyusut, sehingga label durasi tidak melompat mundur;
/// - nilai baru dihaluskan agar tidak berkedip tiap kata;
/// - progres ditahan di bawah 1.0 selama masih diputar, sehingga bar tidak
///   terlihat penuh padahal audio belum selesai.
class PlaybackProgressEstimator {
  /// Panjang teks efektif (karakter non-spasi) sebagai dasar proyeksi.
  final int textLength;

  /// Total tebakan awal sebelum ada pengukuran.
  final Duration initialTotal;

  /// Batas bawah dan atas agar proyeksi tidak liar saat sampel masih sedikit.
  final double minCharsPerSecond;
  final double maxCharsPerSecond;

  /// Bobot nilai baru pada rata-rata bergerak. Semakin kecil, semakin halus.
  final double smoothing;

  Duration? _total;
  double? _charsPerSecond;

  PlaybackProgressEstimator({
    required this.textLength,
    required this.initialTotal,
    this.minCharsPerSecond = 2.0,
    this.maxCharsPerSecond = 60.0,
    this.smoothing = 0.35,
  }) : _total = initialTotal;

  /// Total durasi terkini yang boleh ditampilkan.
  Duration get total => _total ?? initialTotal;

  /// Laju baca terukur (karakter per detik), null bila belum ada sampel.
  double? get charsPerSecond => _charsPerSecond;

  /// Jumlah karakter minimum sebelum proyeksi dipercaya. Sampel dengan satu
  /// dua karakter sangat berisik karena latensi awal mesin TTS.
  int get minimumSampleChars => textLength < 10 ? textLength : 10;

  /// Perbarui taksiran dari satu laporan posisi kata.
  ///
  /// [elapsed] adalah detik nyata yang sudah berjalan, [charIndex] posisi
  /// karakter yang sedang dibacakan.
  void observe({required Duration elapsed, required int charIndex}) {
    if (textLength <= 0) return;
    // Sampel terlalu awal terlalu berisik (jeda engine, latensi awal).
    if (elapsed.inMilliseconds < 1000) return;
    if (charIndex < minimumSampleChars) return;
    if (charIndex > textLength) return;

    final seconds = elapsed.inMilliseconds / 1000.0;
    final measured = charIndex / seconds;
    if (!measured.isFinite || measured <= 0) return;

    final clamped = measured.clamp(minCharsPerSecond, maxCharsPerSecond);
    final previous = _charsPerSecond;
    _charsPerSecond = previous == null
        ? clamped
        : previous + (clamped - previous) * smoothing;

    final estimatedMs = textLength / _charsPerSecond! * 1000;
    if (!estimatedMs.isFinite || estimatedMs <= 0) return;

    final next = Duration(milliseconds: estimatedMs.round());
    // Total tidak boleh menyusut: label durasi hanya boleh bertambah.
    if (_total == null || next > _total!) {
      _total = next;
    }
  }

  /// Tetapkan total dari hasil pengukuran satu bacaan penuh.
  void calibrateTotal(Duration value) {
    if (value <= Duration.zero) return;
    if (_total == null || value > _total!) {
      _total = value;
    }
  }

  /// Progres untuk seek bar.
  ///
  /// Saat masih diputar, nilai ditahan di bawah 1.0 agar bar tidak tampak
  /// penuh sebelum audio benar-benar selesai.
  double progressFor(Duration position, {required bool isPlaying}) {
    final totalMs = total.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    final raw = position.inMilliseconds / totalMs;
    final ceiling = isPlaying ? 0.999 : 1.0;
    return raw.clamp(0.0, ceiling);
  }

  /// Posisi yang aman ditampilkan, tidak melewati total.
  Duration clampPosition(Duration position) {
    final totalMs = total.inMilliseconds;
    if (totalMs <= 0) return Duration.zero;
    return position.inMilliseconds > totalMs ? total : position;
  }
}
