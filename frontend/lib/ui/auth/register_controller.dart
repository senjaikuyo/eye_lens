import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/forgot_password_controller.dart';
import 'package:eye_lens/utils/error_message.dart';

/// Tahap alur pendaftaran akun dengan OTP email.
enum RegisterStep { email, otp, details }

/// Controller alur 3 langkah registrasi OTP:
/// 1. Email (`send-otp`) -> 2. Verifikasi OTP (`verify-otp`) -> 3. Data Akun (`register`).
///
/// Dipakai oleh: [RegisterScreen]. Terhubung ke: [AuthService].
class RegisterController extends ChangeNotifier {
  final AuthService _authService;

  RegisterStep _step = RegisterStep.email;
  SubmitStatus _status = SubmitStatus.idle;
  String _email = '';
  String _otpCode = '';
  String? _registrationToken;
  int _resendCountdown = 0;
  int _otpGeneration = 0;
  String? _emailError;
  String? _otpError;
  Timer? _resendTimer;

  RegisterController({AuthService? authService})
    : _authService = authService ?? AuthService();

  RegisterStep get step => _step;
  int get stepNumber => _step.index + 1;
  SubmitStatus get status => _status;
  bool get isLoading => _status == SubmitStatus.submitting;
  String get email => _email;
  String get otpCode => _otpCode;
  int get resendCountdown => _resendCountdown;
  int get otpGeneration => _otpGeneration;
  String? get emailError => _emailError;
  String? get otpError => _otpError;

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

  void backToEmailStep() {
    _resendTimer?.cancel();
    _step = RegisterStep.email;
    _resendCountdown = 0;
    _otpCode = '';
    _otpError = null;
    _otpGeneration++;
    notifyListeners();
  }

  Future<String?> sendOtp(String rawEmail) async {
    if (isLoading) return null;
    _email = rawEmail.trim().toLowerCase();
    _status = SubmitStatus.submitting;
    _emailError = null;
    notifyListeners();

    try {
      await _authService.sendRegisterOtp(_email);
      _startResendTimer();
      _step = RegisterStep.otp;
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

  Future<String?> resendOtp() async {
    if (_resendCountdown > 0 || isLoading) return null;
    _status = SubmitStatus.submitting;
    _otpError = null;
    notifyListeners();

    try {
      await _authService.sendRegisterOtp(_email);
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
      _registrationToken = await _authService.verifyRegisterOtp(
        email: _email,
        code: _otpCode,
      );
      _resendTimer?.cancel();
      _step = RegisterStep.details;
      _status = SubmitStatus.success;
      return null;
    } catch (e) {
      final msg = readableError(e);
      _otpError = msg;
      _status = SubmitStatus.error;
      return msg;
    } finally {
      notifyListeners();
    }
  }

  Future<String?> submitRegistration({
    required String name,
    required String password,
    required String confirmation,
  }) async {
    if (isLoading || _registrationToken == null) return null;
    _status = SubmitStatus.submitting;
    notifyListeners();

    try {
      await _authService.register(
        name: name.trim(),
        email: _email,
        password: password,
        passwordConfirmation: confirmation,
        registrationToken: _registrationToken,
      );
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
