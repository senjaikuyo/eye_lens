import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_header_widgets.dart';
import 'package:eye_lens/ui/shared/custom_auth_field.dart';
import 'package:eye_lens/ui/shared/eyelash_icon.dart';
import 'package:eye_lens/ui/shared/password_strength_bar.dart';
import 'package:eye_lens/utils/form_validators.dart';

/// Langkah 3 registrasi OTP: form nama, kata sandi (+ indikator kekuatan), dan konfirmasi.
/// Dipakai oleh: [RegisterStepBody].
class RegisterForm extends StatelessWidget {
  final String verifiedEmail;
  final TextEditingController nameController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final FocusNode nameFocus;
  final FocusNode passwordFocus;
  final FocusNode confirmPasswordFocus;
  final bool obscurePassword;
  final bool obscureConfirmPassword;
  final bool isLoading;
  final bool isDark;
  final AppStrings strings;
  final VoidCallback onPasswordChanged;
  final VoidCallback onTogglePassword;
  final VoidCallback onToggleConfirm;
  final VoidCallback onSubmit;

  const RegisterForm({
    super.key,
    required this.verifiedEmail,
    required this.nameController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.nameFocus,
    required this.passwordFocus,
    required this.confirmPasswordFocus,
    required this.obscurePassword,
    required this.obscureConfirmPassword,
    required this.isLoading,
    required this.isDark,
    required this.strings,
    required this.onPasswordChanged,
    required this.onTogglePassword,
    required this.onToggleConfirm,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.registerDetailsTitle,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.white : AppColors.black,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          strings.registerDetailsDesc,
          style: TextStyle(
            fontSize: 18,
            color: isDark ? Colors.white70 : Colors.black87,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  verifiedEmail,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : AppColors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        CustomAuthField(
          label: strings.name,
          controller: nameController,
          focusNode: nameFocus,
          keyboardType: TextInputType.name,
          textInputAction: TextInputAction.next,
          onFieldSubmitted: (_) => passwordFocus.requestFocus(),
          validator: (v) => FormValidators.required(v, strings.nameRequired),
        ),
        const SizedBox(height: 18),
        CustomAuthField(
          label: strings.password,
          controller: passwordController,
          focusNode: passwordFocus,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          onFieldSubmitted: (_) => confirmPasswordFocus.requestFocus(),
          onChanged: (_) => onPasswordChanged(),
          validator: (v) => FormValidators.passwordComplex(
            v,
            emptyMessage: strings.passwordRequired,
            complexityMessage: strings.passwordComplexityRequirements,
          ),
          suffixIcon: EyelashIcon(
            isObscured: obscurePassword,
            onTap: onTogglePassword,
          ),
        ),
        if (passwordController.text.isNotEmpty) ...[
          const SizedBox(height: 8),
          PasswordStrengthBar(
            password: passwordController.text,
            strings: strings,
            isDark: isDark,
          ),
        ],
        const SizedBox(height: 18),
        CustomAuthField(
          label: strings.confirmPassword,
          controller: confirmPasswordController,
          focusNode: confirmPasswordFocus,
          obscureText: obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => onSubmit(),
          validator: (v) => FormValidators.matches(
            passwordController,
            v,
            emptyMessage: strings.passwordRequired,
            mismatchMessage: strings.passwordsDoNotMatch,
          ),
          suffixIcon: EyelashIcon(
            isObscured: obscureConfirmPassword,
            onTap: onToggleConfirm,
          ),
        ),
        const SizedBox(height: 32),
        ForgotPasswordActionButton(
          onPressed: onSubmit,
          label: strings.register,
          isDark: isDark,
          isLoading: isLoading,
        ),
      ],
    );
  }
}
