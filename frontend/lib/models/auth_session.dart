/// Status validasi sesi tersimpan terhadap backend.
///
/// [offline] berarti sesi lokal dipertahankan sampai koneksi pulih.
enum SessionValidation { valid, invalid, offline, noSession }

/// Snapshot token dan identitas pengguna yang dibaca sebagai satu kesatuan.
///
/// Dipakai oleh: [AuthService], [AuthProvider], [SyncService].
class AuthSession {
  final String token;
  final Map<String, dynamic> user;

  const AuthSession({required this.token, required this.user});

  int? get userId => (user['id'] as num?)?.toInt();
}
