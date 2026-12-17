import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/register_controller.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_otp_step.dart';
import 'package:eye_lens/ui/auth/widgets/register_email_step.dart';
import 'package:eye_lens/ui/auth/widgets/register_form.dart';

/// Pemilih langkah aktif (Email -> OTP -> Data Akun) pada [RegisterScreen].
/// Menggunakan ulang [ForgotPasswordOtpStep] agar tampilan & ikon OTP konsisten.
class RegisterStepBody extends StatelessWidget {
  final RegisterController controller;
  final AppStrings strings;
  final bool isDark;
  final TextEditingController emailController;
  final TextEditingController nameController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final FocusNode nameFocus;
  final FocusNode passwordFocus;
  final FocusNode confirmFocus;
  final bool obscurePassword;
  final bool obscureConfirm;
  final VoidCallback onPasswordChanged;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSendOtp;
  final VoidCallback onVerifyOtp;
  final VoidCallback onResendOtp;
  final VoidCallback onSubmitRegister;
  final VoidCallback onLoginTap;

  const RegisterStepBody({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    required this.emailController,
    required this.nameController,
    required this.passwordController,
    required this.confirmController,
    required this.nameFocus,
    required this.passwordFocus,
    required this.confirmFocus,
    required this.obscurePassword,
    required this.obscureConfirm,
    required this.onPasswordChanged,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSendOtp,
    required this.onVerifyOtp,
    required this.onResendOtp,
    required this.onSubmitRegister,
    required this.onLoginTap,
  });

  @override
  Widget build(BuildContext context) {
    return switch (controller.step) {
      RegisterStep.email => RegisterEmailStep(
        strings: strings,
        isDark: isDark,
        isLoading: controller.isLoading,
        emailController: emailController,
        emailError: controller.emailError,
        onEmailChanged: controller.clearEmailError,
        onSubmit: onSendOtp,
        onLoginTap: onLoginTap,
      ),
      RegisterStep.otp => ForgotPasswordOtpStep(
        strings: strings,
        isDark: isDark,
        isLoading: controller.isLoading,
        email: controller.email,
        otpGeneration: controller.otpGeneration,
        otpError: controller.otpError,
        resendCountdown: controller.resendCountdown,
        onOtpChanged: controller.updateOtp,
        onVerify: onVerifyOtp,
        onChangeEmail: controller.backToEmailStep,
        onResend: onResendOtp,
      ),
      RegisterStep.details => RegisterForm(
        verifiedEmail: controller.email,
        nameController: nameController,
        passwordController: passwordController,
        confirmPasswordController: confirmController,
        nameFocus: nameFocus,
        passwordFocus: passwordFocus,
        confirmPasswordFocus: confirmFocus,
        obscurePassword: obscurePassword,
        obscureConfirmPassword: obscureConfirm,
        isLoading: controller.isLoading,
        isDark: isDark,
        strings: strings,
        onPasswordChanged: onPasswordChanged,
        onTogglePassword: onTogglePassword,
        onToggleConfirm: onToggleConfirm,
        onSubmit: onSubmitRegister,
      ),
    };
  }
}
