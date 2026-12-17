import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/forgot_password_controller.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_email_step.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_otp_step.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_reset_step.dart';

/// Pemilih tampilan step aktif (Email / OTP / Reset) untuk [ForgotPasswordScreen].
class ForgotPasswordStepBody extends StatelessWidget {
  final ForgotPasswordController controller;
  final AppStrings strings;
  final bool isDark;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final bool obscurePassword;
  final bool obscureConfirm;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSendCode;
  final VoidCallback onVerifyCode;
  final VoidCallback onResendCode;
  final VoidCallback onResetPassword;

  const ForgotPasswordStepBody({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    required this.emailController,
    required this.passwordController,
    required this.confirmController,
    required this.obscurePassword,
    required this.obscureConfirm,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSendCode,
    required this.onVerifyCode,
    required this.onResendCode,
    required this.onResetPassword,
  });

  @override
  Widget build(BuildContext context) {
    return switch (controller.step) {
      ForgotPasswordStep.email => ForgotPasswordEmailStep(
        strings: strings,
        isDark: isDark,
        isLoading: controller.isLoading,
        emailController: emailController,
        emailError: controller.emailError,
        onEmailChanged: controller.clearEmailError,
        onSubmit: onSendCode,
      ),
      ForgotPasswordStep.otp => ForgotPasswordOtpStep(
        strings: strings,
        isDark: isDark,
        isLoading: controller.isLoading,
        email: controller.email,
        otpGeneration: controller.otpGeneration,
        otpError: controller.otpError,
        resendCountdown: controller.resendCountdown,
        onOtpChanged: controller.updateOtp,
        onVerify: onVerifyCode,
        onChangeEmail: controller.backToEmailStep,
        onResend: onResendCode,
      ),
      ForgotPasswordStep.reset => ForgotPasswordResetStep(
        strings: strings,
        isDark: isDark,
        isLoading: controller.isLoading,
        passwordController: passwordController,
        confirmPasswordController: confirmController,
        obscurePassword: obscurePassword,
        obscureConfirmPassword: obscureConfirm,
        passwordError: controller.passwordError,
        confirmPasswordError: controller.confirmPasswordError,
        onPasswordChanged: controller.clearPasswordError,
        onConfirmPasswordChanged: controller.clearConfirmPasswordError,
        onToggleObscurePassword: onTogglePassword,
        onToggleObscureConfirmPassword: onToggleConfirm,
        onSubmit: onResetPassword,
      ),
    };
  }
}
