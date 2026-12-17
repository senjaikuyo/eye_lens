import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/models/auth_session.dart';

/// Penyimpanan lokal sesi autentikasi dan konfigurasi base URL di SharedPreferences.
///
/// Dipakai oleh: [AuthService], [AuthPasswordService].
class AuthSessionStorage {
  static const String tokenKey = 'auth_token';
  static const String userKey = 'auth_user';
  static const String sessionKey = 'auth_session';
  static const String _serverUrlKey = 'custom_server_base_url';

  static String? _cachedBaseUrl;

  const AuthSessionStorage();

  static Future<String> getBaseUrl() async {
    if (_cachedBaseUrl != null && _cachedBaseUrl!.isNotEmpty) {
      return _cachedBaseUrl!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_serverUrlKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedBaseUrl = saved.trim();
        return _cachedBaseUrl!;
      }
    } catch (_) {}

    _cachedBaseUrl = _defaultBaseUrl;
    return _cachedBaseUrl!;
  }

  static Future<void> setBaseUrl(String url) async {
    var cleanUrl = url.trim();
    if (cleanUrl.endsWith('/')) {
      cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
    }
    if (!cleanUrl.endsWith('/api')) {
      cleanUrl = '$cleanUrl/api';
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_serverUrlKey, cleanUrl);
    } catch (_) {}
    _cachedBaseUrl = cleanUrl;
  }

  static String get baseUrl {
    if (_cachedBaseUrl != null && _cachedBaseUrl!.isNotEmpty) {
      return _cachedBaseUrl!;
    }
    return _defaultBaseUrl;
  }

  static String get _defaultBaseUrl {
    const customUrl = String.fromEnvironment('API_BASE_URL');
    if (customUrl.isNotEmpty) return customUrl;
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000/api';
    }
    return 'http://127.0.0.1:8000/api';
  }

  Future<String?> getToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(tokenKey);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> getUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString(userKey);
      if (userJson == null) return null;
      final decoded = jsonDecode(userJson);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Membaca token dan user sebagai snapshot atomik; otomatis migrasi sesi lama.
  Future<AuthSession?> getSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(sessionKey);
      if (raw != null && raw.isNotEmpty) {
        final session = _decodeSession(raw);
        if (session != null) return session;
      }
      return await _migrateLegacySession(prefs);
    } catch (_) {
      return null;
    }
  }

  Future<AuthSession?> _migrateLegacySession(SharedPreferences prefs) async {
    final token = prefs.getString(tokenKey);
    final userJson = prefs.getString(userKey);
    if (token == null || token.isEmpty || userJson == null) return null;

    final decodedUser = jsonDecode(userJson);
    if (decodedUser is! Map<String, dynamic> || decodedUser['id'] == null) {
      return null;
    }

    final session = AuthSession(token: token, user: decodedUser);
    await prefs.setString(sessionKey, _encodeSession(session));
    return session;
  }

  Future<void> saveSessionFromResponse(Map<String, dynamic> data) async {
    final token = data['access_token'];
    final user = data['user'];
    if (token is! String ||
        token.isEmpty ||
        user is! Map<String, dynamic> ||
        user['id'] == null) {
      throw Exception('Respons autentikasi tidak valid.');
    }
    await saveSession(token, user);
  }

  Future<void> saveSession(String token, Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    final session = AuthSession(token: token, user: user);
    await prefs.setString(sessionKey, _encodeSession(session));
    await prefs.setString(tokenKey, token);
    await prefs.setString(userKey, jsonEncode(user));
  }

  Future<void> clearSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(sessionKey);
      await prefs.remove(tokenKey);
      await prefs.remove(userKey);
    } catch (_) {}
  }

  String _encodeSession(AuthSession session) =>
      jsonEncode({'token': session.token, 'user': session.user});

  AuthSession? _decodeSession(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final token = decoded['token'];
      final user = decoded['user'];
      if (token is String &&
          token.isNotEmpty &&
          user is Map<String, dynamic> &&
          user['id'] != null) {
        return AuthSession(token: token, user: user);
      }
    } catch (_) {}
    return null;
  }
}
