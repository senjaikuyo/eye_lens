import 'dart:convert';

import 'package:http/http.dart' as http;

/// Helper parsing respons HTTP dan pesan error autentikasi Laravel.
///
/// Dipakai oleh: [AuthService], [AuthPasswordService].
class AuthHttpHelper {
  const AuthHttpHelper._();

  static Map<String, String> jsonHeaders({String? bearerToken}) => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
  };

  static bool isSuccess(int statusCode) =>
      statusCode >= 200 && statusCode < 300;

  static Map<String, dynamic> decodeResponse(http.Response response) {
    final rawBody = utf8.decode(response.bodyBytes).trim();
    if (rawBody.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(rawBody);
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{};
    }
  }

  static String extractErrorMessage(
    Map<String, dynamic> data,
    String fallback,
  ) {
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) return first.first.toString();
      if (first is String && first.isNotEmpty) return first;
    }

    final message = data['message'];
    if (message is String && message.trim().isNotEmpty) return message;
    return fallback;
  }

  static String rateLimitMessage(Map<String, dynamic> data) {
    final message = data['message'];
    if (message is String &&
        message.trim().isNotEmpty &&
        message != 'Too Many Requests' &&
        message != 'Too Many Attempts.') {
      return message;
    }

    final retryAfter = data['retry_after'];
    if (retryAfter is num && retryAfter > 0) {
      return 'Terlalu banyak permintaan. Coba lagi dalam ${retryAfter.toInt()} detik.';
    }
    return 'Terlalu banyak permintaan. Silakan coba lagi nanti.';
  }
}
