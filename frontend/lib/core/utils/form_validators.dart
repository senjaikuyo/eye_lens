import 'package:flutter/widgets.dart';

import 'password_validator.dart';

/// Aturan validasi form yang dipakai bersama oleh layar autentikasi.
///
/// Semua pesan error dikirim oleh pemanggil (biasanya `AppStrings`) supaya
/// teks yang tampil tetap sama seperti validasi manual sebelumnya.
class FormValidators {
  const FormValidators._();

  /// Pola yang sama dengan validasi manual lama di layar login, daftar,
  /// dan lupa kata sandi.
  static final RegExp _emailPattern = RegExp(
    r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
  );

  static bool isValidEmail(String? value) =>
      _emailPattern.hasMatch((value ?? '').trim());

  static String? email(String? value, String message) {
    final email = (value ?? '').trim();
    if (email.isEmpty || !_emailPattern.hasMatch(email)) return message;
    return null;
  }

  static String? required(String? value, String message) =>
      (value ?? '').trim().isEmpty ? message : null;

  static String? passwordComplex(
    String? value, {
    required String emptyMessage,
    required String complexityMessage,
  }) {
    final password = value ?? '';
    if (password.isEmpty) return emptyMessage;
    if (!PasswordValidator.isComplex(password)) return complexityMessage;
    return null;
  }

  static String? passwordMinLength(
    String? value,
    int minLength, {
    required String emptyMessage,
    required String tooShortMessage,
  }) {
    final password = value ?? '';
    if (password.isEmpty) return emptyMessage;
    if (password.length < minLength) return tooShortMessage;
    return null;
  }

  /// Validasi silang: isian harus sama dengan isi [other].
  static String? matches(
    TextEditingController other,
    String? value, {
    required String emptyMessage,
    required String mismatchMessage,
  }) {
    final text = value ?? '';
    if (text.isEmpty) return emptyMessage;
    if (text != other.text) return mismatchMessage;
    return null;
  }

  /// Validasi silang: isian tidak boleh sama dengan isi [other].
  static String? differentFrom(
    TextEditingController other,
    String? value,
    String message,
  ) {
    final text = value ?? '';
    if (text.isNotEmpty && text == other.text) return message;
    return null;
  }
}
