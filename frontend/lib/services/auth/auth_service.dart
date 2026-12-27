import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:eye_lens/models/auth_session.dart';
import 'package:eye_lens/services/auth/auth_http_helper.dart';
import 'package:eye_lens/services/auth/auth_password_service.dart';
import 'package:eye_lens/services/auth/auth_session_storage.dart';

export 'package:eye_lens/models/auth_session.dart';

/// Layanan autentikasi HTTP Laravel Sanctum dan manajemen sesi lokal.
///
/// Alur Startup & Auth (Langkah 5 dari 5):
/// 1. `main.dart` — muat sesi awal
/// 2. [SplashScreen] — arahkan ke onboarding, login, atau home
/// 3. [LoginScreen] / [RegisterScreen] — form kredensial
/// 4. [AuthProvider] — simpan state login & sinkronkan scope database
/// 5. [AuthService] *(di sini)* — komunikasi API auth & penyimpanan sesi lokal
class AuthService {
  static const bool isStaticLogin = bool.fromEnvironment('STATIC_LOGIN');
  static const String tokenKey = AuthSessionStorage.tokenKey;
  static const String userKey = AuthSessionStorage.userKey;
  static const String sessionKey = AuthSessionStorage.sessionKey;
  static const Duration requestTimeout = Duration(seconds: 15);

  /// Timeout khusus pengiriman OTP: server mengantre email, tetapi
  /// jaringan seluler lambat tidak boleh membuat aplikasi menyerah
  /// sebelum respons sukses diterima.
  static const Duration otpTimeout = Duration(seconds: 30);

  final http.Client _client;
  final bool _staticLogin;
  final AuthSessionStorage _storage;
  late final AuthPasswordService _passwordService;

  AuthService({http.Client? client, bool? staticLogin})
    : _client = client ?? http.Client(),
      _staticLogin = staticLogin ?? isStaticLogin,
      _storage = const AuthSessionStorage() {
    _passwordService = AuthPasswordService(
      client: _client,
      storage: _storage,
      staticLogin: _staticLogin,
      timeout: requestTimeout,
    );
  }

  static Future<String> getBaseUrl() => AuthSessionStorage.getBaseUrl();
  static Future<void> setBaseUrl(String url) =>
      AuthSessionStorage.setBaseUrl(url);
  static String get baseUrl => AuthSessionStorage.baseUrl;

  /// Mengirim kode OTP 6 digit ke email sebelum pendaftaran akun.
  Future<String> sendRegisterOtp(String email) async {
    if (_staticLogin) return 'Kode verifikasi telah dikirim ke email Anda.';

    final currentBaseUrl = await getBaseUrl();
    final response = await _client
        .post(
          Uri.parse('$currentBaseUrl/register/send-otp'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode({'email': email.trim()}),
        )
        .timeout(otpTimeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (response.statusCode == 429) {
      throw Exception(AuthHttpHelper.rateLimitMessage(data));
    }
    if (AuthHttpHelper.isSuccess(response.statusCode)) {
      return data['message'] ?? 'Kode verifikasi telah dikirim ke email Anda.';
    }
    throw Exception(
      AuthHttpHelper.extractErrorMessage(
        data,
        'Gagal mengirim kode verifikasi.',
      ),
    );
  }

  /// Verifikasi kode OTP registrasi 6 digit dan kembalikan `registration_token`.
  Future<String> verifyRegisterOtp({
    required String email,
    required String code,
  }) async {
    if (_staticLogin) return 'static-registration-token';

    final currentBaseUrl = await getBaseUrl();
    final response = await _client
        .post(
          Uri.parse('$currentBaseUrl/register/verify-otp'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode({'email': email.trim(), 'code': code.trim()}),
        )
        .timeout(requestTimeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (response.statusCode == 429) {
      throw Exception(AuthHttpHelper.rateLimitMessage(data));
    }
    if (!AuthHttpHelper.isSuccess(response.statusCode)) {
      throw Exception(
        AuthHttpHelper.extractErrorMessage(
          data,
          'Kode verifikasi tidak valid.',
        ),
      );
    }

    final token = data['registration_token'];
    if (token is String && token.isNotEmpty) return token;
    throw Exception('Token registrasi tidak ditemukan pada respons server.');
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String passwordConfirmation,
    String? registrationToken,
  }) async {
    if (_staticLogin) {
      final data = _buildStaticAuthPayload(email: email);
      await _storage.saveSessionFromResponse(data);
      return data;
    }

    return _postAuth(
      endpoint: '/register',
      body: {
        'email': email,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'registration_token': ?registrationToken,
      },
      fallbackError: 'Pendaftaran gagal. Silakan coba lagi.',
    );
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    if (_staticLogin) {
      final data = _buildStaticAuthPayload(email: email);
      await _storage.saveSessionFromResponse(data);
      return data;
    }

    return _postAuth(
      endpoint: '/login',
      body: {'email': email, 'password': password},
      fallbackError: 'Gagal masuk. Periksa email dan kata sandi.',
    );
  }

  Future<Map<String, dynamic>> _postAuth({
    required String endpoint,
    required Map<String, dynamic> body,
    required String fallbackError,
  }) async {
    final currentBaseUrl = await getBaseUrl();
    final response = await _client
        .post(
          Uri.parse('$currentBaseUrl$endpoint'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode(body),
        )
        .timeout(requestTimeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (AuthHttpHelper.isSuccess(response.statusCode)) {
      await _storage.saveSessionFromResponse(data);
      return data;
    }
    throw Exception(AuthHttpHelper.extractErrorMessage(data, fallbackError));
  }

  Future<String> requestPasswordReset(String email) =>
      _passwordService.requestPasswordReset(email);

  Future<String> verifyResetCode({
    required String email,
    required String code,
  }) => _passwordService.verifyResetCode(email: email, code: code);

  Future<String> resetPassword({
    required String email,
    required String resetToken,
    required String password,
    required String passwordConfirmation,
  }) => _passwordService.resetPassword(
    email: email,
    resetToken: resetToken,
    password: password,
    passwordConfirmation: passwordConfirmation,
  );

  Future<String> changePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) => _passwordService.changePassword(
    currentPassword: currentPassword,
    password: password,
    passwordConfirmation: passwordConfirmation,
  );

  Future<void> logout() async {
    if (_staticLogin) {
      await _storage.clearSession();
      return;
    }

    final token = await getToken();
    if (token != null && token.isNotEmpty) {
      await _notifyBackendLogout(token);
    }
    await _storage.clearSession();
  }

  Future<void> _notifyBackendLogout(String token) async {
    try {
      final currentBaseUrl = await getBaseUrl();
      await _client
          .post(
            Uri.parse('$currentBaseUrl/logout'),
            headers: AuthHttpHelper.jsonHeaders(bearerToken: token),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Tetap lanjut bersihkan sesi lokal saat offline.
    }
  }

  Future<String?> getToken() => _storage.getToken();
  Future<Map<String, dynamic>?> getUser() => _storage.getUser();
  Future<AuthSession?> getSession() => _storage.getSession();
  Future<void> clearSession() => _storage.clearSession();

  /// Validasi token ke `GET /api/me` bila perangkat online.
  Future<SessionValidation> validateSession() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return SessionValidation.noSession;
    if (_staticLogin) return SessionValidation.valid;

    try {
      final currentBaseUrl = await getBaseUrl();
      final response = await _client
          .get(
            Uri.parse('$currentBaseUrl/me'),
            headers: AuthHttpHelper.jsonHeaders(bearerToken: token),
          )
          .timeout(const Duration(seconds: 10));

      if (await getToken() != token) return SessionValidation.offline;
      return await _handleValidationResponse(token, response);
    } on TimeoutException {
      return SessionValidation.offline;
    } on http.ClientException {
      return SessionValidation.offline;
    } catch (_) {
      return SessionValidation.offline;
    }
  }

  Future<SessionValidation> _handleValidationResponse(
    String token,
    http.Response response,
  ) async {
    if (response.statusCode == 200) {
      final user = AuthHttpHelper.decodeResponse(response)['user'];
      if (user is Map<String, dynamic>) await _storage.saveSession(token, user);
      return SessionValidation.valid;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _storage.clearSession();
      return SessionValidation.invalid;
    }
    return SessionValidation.offline;
  }

  Map<String, dynamic> _buildStaticAuthPayload({String? email}) {
    final cleanEmail = (email ?? '').trim();
    return {
      'access_token': 'static-local-token',
      'user': {
        'id': 1,
        'email': cleanEmail.isNotEmpty ? cleanEmail : 'user@eyelens.local',
      },
    };
  }
}
