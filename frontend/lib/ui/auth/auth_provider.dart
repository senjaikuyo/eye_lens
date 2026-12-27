import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/database/database_helper.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/services/sync/sync_service.dart';

/// Status sesi autentikasi global.
enum AuthStatus {
  initial,
  authenticated,
  offlineAuthenticated,
  unauthenticated,
}

/// State autentikasi yang bersumber dari [AuthService] dan menyelaraskan
/// scope pengguna pada [DatabaseHelper].
///
/// Alur Startup & Auth (Langkah 4 dari 5):
/// 1. `main.dart` — muat sesi awal
/// 2. [SplashScreen] — arahkan ke onboarding, login, atau home
/// 3. [LoginScreen] / [RegisterScreen] — form kredensial
/// 4. [AuthProvider] *(di sini)* — simpan state login & scope database
/// 5. [AuthService] — komunikasi API auth & penyimpanan sesi lokal
class AuthProvider extends ChangeNotifier {
  final AuthService _authService;

  AuthStatus _status = AuthStatus.initial;
  int? _userId;
  String? _token;
  String? _email;
  bool _sessionExpired = false;

  AuthProvider({AuthService? authService})
    : _authService = authService ?? AuthService();

  AuthStatus get status => _status;
  int? get userId => _userId;
  String? get token => _token;
  String? get email => _email;

  bool get isLoaded => _status != AuthStatus.initial;
  bool get isOfflineSession => _status == AuthStatus.offlineAuthenticated;
  bool get isAuthenticated => _token != null && _userId != null;

  /// True setelah server menolak sesi tersimpan, sampai login berikutnya.
  bool get sessionExpired => _sessionExpired;

  /// Memuat identitas dari sesi tersimpan dan menyelaraskan scope data lokal.
  Future<void> load() async {
    final session = await _authService.getSession();
    _applyUser(session?.user);
    _token = session?.token;
    if (isAuthenticated) _sessionExpired = false;
    _status = isAuthenticated
        ? AuthStatus.authenticated
        : AuthStatus.unauthenticated;

    await _syncDatabaseScope();
    notifyListeners();
  }

  /// Dipanggil setelah login/register berhasil.
  Future<void> refresh() async {
    await load();
    if (isAuthenticated) {
      unawaited(SyncService.instance.syncPending());
    }
  }

  /// Validasi sesi tersimpan ke backend; pertahankan sesi saat offline.
  Future<void> validateSession() async {
    if (!isAuthenticated) return;

    final result = await _authService.validateSession();
    switch (result) {
      case SessionValidation.valid:
        await _handleValidSession();
      case SessionValidation.invalid:
      case SessionValidation.noSession:
        _resetCredentials(AuthStatus.unauthenticated);
        _sessionExpired = true;
        DatabaseHelper.instance.clearCurrentUser();
        notifyListeners();
      case SessionValidation.offline:
        _status = AuthStatus.offlineAuthenticated;
        notifyListeners();
    }
  }

  Future<void> clear() async {
    _resetCredentials(AuthStatus.unauthenticated);
    DatabaseHelper.instance.clearCurrentUser();
    notifyListeners();
  }

  Future<void> _handleValidSession() async {
    _status = AuthStatus.authenticated;
    final session = await _authService.getSession();
    _applyUser(session?.user);
    await _syncDatabaseScope();
    notifyListeners();
  }

  Future<void> _syncDatabaseScope() async {
    final dbHelper = DatabaseHelper.instance;
    if (_userId != null) {
      await dbHelper.setCurrentUserId(_userId!);
      return;
    }
    dbHelper.clearCurrentUser();
  }

  void _applyUser(Map<String, dynamic>? user) {
    _userId = (user?['id'] as num?)?.toInt();
    _email = user?['email'] as String?;
  }

  void _resetCredentials(AuthStatus nextStatus) {
    _userId = null;
    _token = null;
    _email = null;
    _status = nextStatus;
  }
}
