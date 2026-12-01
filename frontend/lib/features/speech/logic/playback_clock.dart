/// Jam monoton yang menggerakkan seek bar berdasarkan waktu nyata.
///
/// Posisi dihitung dari selisih [DateTime], bukan dari callback kata, sehingga
/// bar tetap maju saat TTS diam sebentar (jeda antar kata maupun jeda 300 ms
/// antar paragraf). Callback kata hanya dipakai untuk memberi [anchorTo] agar
/// jam tidak melenceng jauh dari teks yang sedang dibacakan.
class PlaybackClock {
  PlaybackClock({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  Duration _basePosition = Duration.zero;
  DateTime _baseTime = DateTime.fromMillisecondsSinceEpoch(0);
  double _rate = 1.0;
  bool _running = false;

  /// Selisih sekecil ini dianggap wajar dan tidak dikoreksi.
  static const Duration driftTolerance = Duration(milliseconds: 400);

  /// Selisih sebesar ini (misalnya setelah seek) langsung disamakan.
  static const Duration snapThreshold = Duration(seconds: 3);

  static const double _catchUpRate = 1.15;

  bool get isRunning => _running;

  /// Posisi saat ini. Selalu maju selama [isRunning] bernilai true.
  Duration get position {
    if (!_running) return _basePosition;
    final elapsed = _now().difference(_baseTime);
    if (elapsed <= Duration.zero) return _basePosition;
    return _basePosition + elapsed * _rate;
  }

  /// Mulai atau lanjutkan jam dari posisi terakhir. Aman dipanggil berulang
  /// kali (handler start TTS terpicu di setiap potongan/paragraf) tanpa
  /// membuat posisi melompat.
  void start() {
    if (_running) return;
    _running = true;
    _baseTime = _now();
    _rate = 1.0;
  }

  /// Hentikan jam pada posisi sekarang.
  void pause() {
    if (!_running) return;
    _basePosition = position;
    _running = false;
    _rate = 1.0;
  }

  /// Pindahkan posisi (dipakai saat seek atau saat mulai dari indeks tertentu).
  void seek(Duration position) {
    _basePosition = position < Duration.zero ? Duration.zero : position;
    _baseTime = _now();
    _rate = 1.0;
  }

  /// Kembalikan ke awal dan hentikan jam.
  void reset() {
    _basePosition = Duration.zero;
    _baseTime = _now();
    _rate = 1.0;
    _running = false;
  }

  /// Samakan jam dengan posisi kata yang baru dilaporkan TTS.
  ///
  /// Jam tidak pernah diperlambat di bawah detik asli: bila jam tertinggal
  /// dari kata, jam mengejar lebih cepat; bila jam sudah di depan, posisi
  /// dibiarkan (kecuali selisihnya sangat besar, misalnya setelah seek).
  void anchorTo(Duration anchor) {
    if (!_running) return;
    final current = position;
    final diff = anchor - current;

    if (diff.abs() <= driftTolerance) {
      _setRate(1.0);
      return;
    }
    if (diff.abs() >= snapThreshold) {
      if (diff > Duration.zero) {
        // Jam jauh di belakang kata (misalnya setelah seek maju): samakan.
        seek(anchor);
      } else {
        // Jam jauh di depan kata. Ini wajar bila estimasi durasi lebih cepat
        // dari audio asli; bar tetap mengikuti detik nyata, tidak mundur.
        _setRate(1.0);
      }
      return;
    }
    if (diff > Duration.zero) {
      _setRate(_catchUpRate);
    } else {
      // Jam sedikit di depan kata: biarkan berjalan normal agar tetap sesuai
      // detik nyata, tidak melambat dan tidak mundur.
      _setRate(1.0);
    }
  }

  /// Hitung ulang posisi lalu jadikan acuan waktu berikutnya.
  Duration tick() {
    final current = position;
    if (_running) {
      _basePosition = current;
      _baseTime = _now();
    }
    return current;
  }

  void _setRate(double rate) {
    _basePosition = position;
    _baseTime = _now();
    _rate = rate;
  }
}
