import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:eye_lens/services/auth/auth_http_helper.dart';
import 'package:eye_lens/services/auth/auth_session_storage.dart';

/// Menangani alur OTP lupa kata sandi, reset kata sandi, dan ganti kata sandi.
///
/// Dipakai oleh: [AuthService], [ForgotPasswordScreen], [ChangePasswordScreen].
class AuthPasswordService {
  final http.Client client;
  final AuthSessionStorage storage;
  final bool staticLogin;
  final Duration timeout;
  final Duration otpTimeout;

  const AuthPasswordService({
    required this.client,
    required this.storage,
    required this.staticLogin,
    required this.timeout,
    this.otpTimeout = const Duration(seconds: 30),
  });

  Future<String> requestPasswordReset(String email) async {
    if (staticLogin) return 'Kode verifikasi telah dikirim.';

    final baseUrl = await AuthSessionStorage.getBaseUrl();
    final response = await client
        .post(
          Uri.parse('$baseUrl/forgot-password/send-otp'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode({'email': email.trim()}),
        )
        .timeout(otpTimeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (response.statusCode == 429) {
      throw Exception(AuthHttpHelper.rateLimitMessage(data));
    }
    if (AuthHttpHelper.isSuccess(response.statusCode)) {
      return data['message'] ?? 'Kode verifikasi telah dikirim.';
    }
    throw Exception(
      AuthHttpHelper.extractErrorMessage(
        data,
        'Gagal mengirim kode verifikasi.',
      ),
    );
  }

  Future<String> verifyResetCode({
    required String email,
    required String code,
  }) async {
    if (staticLogin) return 'static-reset-token';

    final baseUrl = await AuthSessionStorage.getBaseUrl();
    final response = await client
        .post(
          Uri.parse('$baseUrl/forgot-password/verify'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode({'email': email.trim(), 'code': code.trim()}),
        )
        .timeout(timeout);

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

    final resetToken = data['reset_token'];
    if (resetToken is String && resetToken.isNotEmpty) return resetToken;
    throw Exception('Reset token tidak ditemukan pada respons server.');
  }

  Future<String> resetPassword({
    required String email,
    required String resetToken,
    required String password,
    required String passwordConfirmation,
  }) async {
    if (staticLogin) {
      await storage.clearSession();
      return 'Kata sandi berhasil diperbarui.';
    }

    final baseUrl = await AuthSessionStorage.getBaseUrl();
    final response = await client
        .post(
          Uri.parse('$baseUrl/forgot-password/reset'),
          headers: AuthHttpHelper.jsonHeaders(),
          body: jsonEncode({
            'email': email.trim(),
            'reset_token': resetToken,
            'password': password,
            'password_confirmation': passwordConfirmation,
          }),
        )
        .timeout(timeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (response.statusCode == 429) {
      throw Exception(AuthHttpHelper.rateLimitMessage(data));
    }
    if (AuthHttpHelper.isSuccess(response.statusCode)) {
      await storage.clearSession();
      return data['message'] ?? 'Kata sandi berhasil diperbarui.';
    }
    throw Exception(
      AuthHttpHelper.extractErrorMessage(data, 'Gagal memperbarui kata sandi.'),
    );
  }

  Future<String> changePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    if (staticLogin) return 'Kata sandi berhasil diperbarui.';

    final token = await storage.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Sesi Anda telah berakhir. Silakan masuk kembali.');
    }

    final baseUrl = await AuthSessionStorage.getBaseUrl();
    final response = await client
        .put(
          Uri.parse('$baseUrl/change-password'),
          headers: AuthHttpHelper.jsonHeaders(bearerToken: token),
          body: jsonEncode({
            'current_password': currentPassword,
            'password': password,
            'password_confirmation': passwordConfirmation,
          }),
        )
        .timeout(timeout);

    final data = AuthHttpHelper.decodeResponse(response);
    if (response.statusCode == 429) {
      throw Exception(AuthHttpHelper.rateLimitMessage(data));
    }
    if (response.statusCode == 401) {
      await storage.clearSession();
      throw Exception('Sesi Anda telah berakhir. Silakan masuk kembali.');
    }
    if (AuthHttpHelper.isSuccess(response.statusCode)) {
      return data['message'] ?? 'Kata sandi berhasil diperbarui.';
    }
    throw Exception(
      AuthHttpHelper.extractErrorMessage(data, 'Gagal memperbarui kata sandi.'),
    );
  }
}
