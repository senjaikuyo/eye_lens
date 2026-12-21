import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/register_controller.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_header_widgets.dart';
import 'package:eye_lens/ui/auth/widgets/register_step_body.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar pendaftaran akun 3 langkah dengan verifikasi OTP email.
/// Dipakai dari: [LoginScreen]. Dikelola oleh: [RegisterController] -> [AuthService].
class RegisterScreen extends StatefulWidget {
  final AuthService? authService;
  const RegisterScreen({super.key, this.authService});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _passFocus = FocusNode();
  final _confirmFocus = FocusNode();
  late final RegisterController _ctrl;
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _ctrl = RegisterController(authService: widget.authService);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    for (final c in [_emailCtrl, _passCtrl, _confirmCtrl]) {
      c.dispose();
    }
    for (final f in [_passFocus, _confirmFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  bool _validate() =>
      AuthService.isStaticLogin || (_formKey.currentState?.validate() ?? false);

  void _showErr(String? err) {
    if (err != null && mounted) {
      context.showSnack(err, backgroundColor: Colors.red);
    }
  }

  Future<void> _onResend(AppStrings s) async {
    final err = await _ctrl.resendOtp();
    if (!mounted) return;
    if (err != null) return _showErr(err);
    context.showSnack(
      '${s.codeSentTo} ${_ctrl.email}',
      backgroundColor: Colors.green,
    );
  }

  Future<void> _onRegister(AppStrings s) async {
    if (!_validate()) return;
    final err = await _ctrl.submitRegistration(
      password: _passCtrl.text,
      confirmation: _confirmCtrl.text,
    );
    if (!mounted) return;
    if (err != null) return _showErr(err);
    context.showSnack(
      s.registerSuccess,
      backgroundColor: AppColors.black,
      duration: const Duration(seconds: 2),
    );
    context.navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final strings = AppStrings.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(
          color: isDark ? AppColors.white : AppColors.black,
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _ctrl,
          builder: (_, _) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  ForgotPasswordStepIndicator(
                    currentStep: _ctrl.stepNumber,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 36),
                  RegisterStepBody(
                    controller: _ctrl,
                    strings: strings,
                    isDark: isDark,
                    emailController: _emailCtrl,
                    passwordController: _passCtrl,
                    confirmController: _confirmCtrl,
                    passwordFocus: _passFocus,
                    confirmFocus: _confirmFocus,
                    obscurePassword: _obscurePass,
                    obscureConfirm: _obscureConfirm,
                    onPasswordChanged: () => setState(() {}),
                    onTogglePassword: () =>
                        setState(() => _obscurePass = !_obscurePass),
                    onToggleConfirm: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    onSendOtp: () async => _validate()
                        ? _showErr(await _ctrl.sendOtp(_emailCtrl.text))
                        : null,
                    onVerifyOtp: () async => _showErr(await _ctrl.verifyOtp()),
                    onResendOtp: () => _onResend(strings),
                    onSubmitRegister: () => _onRegister(strings),
                    onLoginTap: () => context.navigator.pop(),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
