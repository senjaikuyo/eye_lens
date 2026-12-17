import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/utils/error_message.dart';

/// Tahap alur lupa kata sandi.
enum ForgotPasswordStep { email, otp, reset }

/// Status pengiriman form pada alur lupa kata sandi.
enum SubmitStatus { idle, submitting, success, error }

/// Controller alur 3 langkah lupa kata sandi (email -> OTP -> kata sandi baru).
///
/// Dipakai oleh: [ForgotPasswordScreen]. Terhubung ke: [AuthService].
class ForgotPasswordController extends ChangeNotifier {
  final AuthService _authService;

  ForgotPasswordStep _step = ForgotPasswordStep.email;
  SubmitStatus _status = SubmitStatus.idle;
  String _email = '';
  String _otpCode = '';
  String? _resetToken;
  int _resendCountdown = 0;
  int _otpGeneration = 0;
  String? _emailError;
  String? _otpError;
  String? _passwordError;
  String? _confirmPasswordError;
  Timer? _resendTimer;

  ForgotPasswordController({AuthService? authService})
    : _authService = authService ?? AuthService();

  ForgotPasswordStep get step => _step;
  int get stepNumber => _step.index + 1;
  SubmitStatus get status => _status;
  bool get isLoading => _status == SubmitStatus.submitting;
  String get email => _email;
  String get otpCode => _otpCode;
  int get resendCountdown => _resendCountdown;
  int get otpGeneration => _otpGeneration;
  String? get emailError => _emailError;
  String? get otpError => _otpError;
  String? get passwordError => _passwordError;
  String? get confirmPasswordError => _confirmPasswordError;

  void clearEmailError() {
    if (_emailError == null) return;
    _emailError = null;
    notifyListeners();
  }

  void updateOtp(String code) {
    _otpCode = code;
    _otpError = null;
    notifyListeners();
  }

  void clearPasswordError() {
    if (_passwordError == null) return;
    _passwordError = null;
    notifyListeners();
  }

  void clearConfirmPasswordError() {
    if (_confirmPasswordError == null) return;
    _confirmPasswordError = null;
    notifyListeners();
  }

  void backToEmailStep() {
    _resendTimer?.cancel();
    _step = ForgotPasswordStep.email;
    _resendCountdown = 0;
    _otpCode = '';
    _otpError = null;
    _otpGeneration++;
    notifyListeners();
  }

  Future<String?> sendCode(String rawEmail) async {
    if (isLoading) return null;
    _email = rawEmail.trim().toLowerCase();
    _status = SubmitStatus.submitting;
    notifyListeners();

    try {
      await _authService.requestPasswordReset(_email);
      _startResendTimer();
      _step = ForgotPasswordStep.otp;
      _otpCode = '';
      _otpError = null;
      _otpGeneration++;
      _status = SubmitStatus.success;
      return null;
    } catch (e) {
      _status = SubmitStatus.error;
      return readableError(e);
    } finally {
      notifyListeners();
    }
  }

  Future<String?> resendCode() async {
    if (_resendCountdown > 0 || isLoading) return null;
    _status = SubmitStatus.submitting;
    _otpError = null;
    notifyListeners();

    try {
      await _authService.requestPasswordReset(_email);
      _startResendTimer();
      _otpCode = '';
      _otpError = null;
      _otpGeneration++;
      _status = SubmitStatus.success;
      return null;
    } catch (e) {
      _status = SubmitStatus.error;
      return readableError(e);
    } finally {
      notifyListeners();
    }
  }

  Future<String?> verifyOtp() async {
    if (isLoading) return null;
    if (!AuthService.isStaticLogin && _otpCode.length != 6) {
      _otpError = 'Harap isi 6 digit kode verifikasi';
      notifyListeners();
      return null;
    }

    _otpError = null;
    _status = SubmitStatus.submitting;
    notifyListeners();

    try {
      _resetToken = await _authService.verifyResetCode(
        email: _email,
        code: _otpCode,
      );
      _step = ForgotPasswordStep.reset;
      _status = SubmitStatus.success;
      return null;
    } catch (e) {
      final message = readableError(e);
      _otpError = message;
      _status = SubmitStatus.error;
      return message;
    } finally {
      notifyListeners();
    }
  }

  Future<String?> resetPassword(String password, String confirmation) async {
    if (isLoading || _resetToken == null) return null;
    _status = SubmitStatus.submitting;
    notifyListeners();

    try {
      await _authService.resetPassword(
        email: _email,
        resetToken: _resetToken!,
        password: password,
        passwordConfirmation: confirmation,
      );
      await _authService.logout();
      _status = SubmitStatus.success;
      return null;
    } catch (e) {
      _status = SubmitStatus.error;
      return readableError(e);
    } finally {
      notifyListeners();
    }
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _resendCountdown = 60;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCountdown > 1) {
        _resendCountdown--;
      } else {
        _resendCountdown = 0;
        timer.cancel();
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }
}
