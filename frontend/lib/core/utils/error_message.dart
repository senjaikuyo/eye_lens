/// Mengubah pesan exception menjadi teks yang siap ditampilkan ke pengguna.
String readableError(Object error) {
  const prefix = 'Exception: ';
  final message = error.toString();
  return message.startsWith(prefix) ? message.substring(prefix.length) : message;
}
