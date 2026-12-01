/// Aksi yang dihasilkan tombol back pada layar baca.
enum SpeechBackAction {
  /// Kembali ke mode gambar tanpa menutup layar.
  switchToImage,

  /// Tutup layar dan kembali ke halaman sebelumnya.
  popScreen,
}

/// Menentukan perilaku back pada layar baca.
///
/// Aturan:
/// - Dari mode teks pada layar yang punya gambar, kembali ke mode gambar dulu.
/// - Selain itu (mode gambar, atau layar tanpa gambar seperti dari riwayat),
///   langsung menutup layar.
///
/// Fungsi murni agar seluruh kombinasi kondisi dapat diuji tanpa widget.
SpeechBackAction resolveSpeechBackAction({
  required bool isTextView,
  required bool hasImage,
}) {
  if (isTextView && hasImage) return SpeechBackAction.switchToImage;
  return SpeechBackAction.popScreen;
}
