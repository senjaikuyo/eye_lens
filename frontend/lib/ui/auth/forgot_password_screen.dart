import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/forgot_password_controller.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_header_widgets.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_step_body.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_success_dialog.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar lupa kata sandi 3 langkah (Email -> OTP -> Sandi Baru).
/// Dipakai dari: [LoginScreen]. Dikelola oleh: [ForgotPasswordController].
class ForgotPasswordScreen extends StatefulWidget {
  final AuthService? authService;
  const ForgotPasswordScreen({super.key, this.authService});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  late final ForgotPasswordController _ctrl;
  bool _obscurePass = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _ctrl = ForgotPasswordController(authService: widget.authService);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  bool _validate() => AuthService.isStaticLogin || (_formKey.currentState?.validate() ?? false);

  void _showErr(String? err) {
    if (err != null && mounted) context.showSnack(err, backgroundColor: Colors.red);
  }

  Future<void> _onResend(AppStrings s) async {
    final err = await _ctrl.resendCode();
    if (!mounted) return;
    if (err != null) return _showErr(err);
    context.showSnack('${s.codeSentTo} ${_ctrl.email}', backgroundColor: Colors.green);
  }

  Future<void> _onReset(AppStrings s) async {
    if (!_validate()) return;
    final err = await _ctrl.resetPassword(_passCtrl.text, _confirmCtrl.text);
    if (!mounted) return;
    if (err != null) return _showErr(err);
    await ForgotPasswordSuccessDialog.show(context, strings: s, isDark: context.isDarkMode);
    if (!mounted) return;
    context.navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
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
        iconTheme: IconThemeData(color: isDark ? AppColors.white : AppColors.black),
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
                  ForgotPasswordStepIndicator(currentStep: _ctrl.stepNumber, isDark: isDark),
                  const SizedBox(height: 36),
                  ForgotPasswordStepBody(
                    controller: _ctrl,
                    strings: strings,
                    isDark: isDark,
                    emailController: _emailCtrl,
                    passwordController: _passCtrl,
                    confirmController: _confirmCtrl,
                    obscurePassword: _obscurePass,
                    obscureConfirm: _obscureConfirm,
                    onTogglePassword: () => setState(() => _obscurePass = !_obscurePass),
                    onToggleConfirm: () => setState(() => _obscureConfirm = !_obscureConfirm),
                    onSendCode: () async => _validate() ? _showErr(await _ctrl.sendCode(_emailCtrl.text)) : null,
                    onVerifyCode: () async => _showErr(await _ctrl.verifyOtp()),
                    onResendCode: () => _onResend(strings),
                    onResetPassword: () => _onReset(strings),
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
