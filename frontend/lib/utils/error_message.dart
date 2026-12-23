import 'dart:async';
import 'dart:io';

/// Mengubah pesan exception menjadi teks yang siap ditampilkan ke pengguna.
String readableError(Object error) {
  if (error is TimeoutException) {
    return 'Permintaan timeout, periksa koneksi lalu coba lagi. '
        'Kode mungkin tetap terkirim, cek email Anda.';
  }
  if (error is SocketException) {
    return 'Tidak dapat terhubung ke server. Periksa koneksi internet '
        'Anda lalu coba lagi.';
  }
  const prefix = 'Exception: ';
  final message = error.toString();
  return message.startsWith(prefix)
      ? message.substring(prefix.length)
      : message;
}
