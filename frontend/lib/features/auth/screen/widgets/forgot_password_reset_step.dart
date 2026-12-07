import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/utils/form_validators.dart';
import 'package:eye_lens/core/widgets/custom_auth_field.dart';
import 'package:eye_lens/core/widgets/eyelash_icon.dart';
import 'package:eye_lens/core/widgets/password_strength_bar.dart';
import 'package:eye_lens/features/auth/screen/widgets/forgot_password_header_widgets.dart';

class ForgotPasswordResetStep extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isLoading;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final bool obscurePassword;
  final bool obscureConfirmPassword;
  final String? passwordError;
  final String? confirmPasswordError;
  final VoidCallback onPasswordChanged;
  final VoidCallback onConfirmPasswordChanged;
  final VoidCallback onToggleObscurePassword;
  final VoidCallback onToggleObscureConfirmPassword;
  final VoidCallback onSubmit;

  const ForgotPasswordResetStep({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isLoading,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.obscurePassword,
    required this.obscureConfirmPassword,
    required this.passwordError,
    required this.confirmPasswordError,
    required this.onPasswordChanged,
    required this.onConfirmPasswordChanged,
    required this.onToggleObscurePassword,
    required this.onToggleObscureConfirmPassword,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final passwordText = passwordController.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.createNewPassword,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.white : AppColors.black,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          strings.forgotPasswordStep3Desc,
          style: TextStyle(
            fontSize: 18,
            color: isDark ? Colors.white70 : Colors.black87,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 24),
        CustomAuthField(
          label: strings.newPassword,
          controller: passwordController,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          validator: (value) => FormValidators.passwordComplex(
            value,
            emptyMessage: strings.passwordRequired,
            complexityMessage: strings.passwordComplexityRequirements,
          ),
          errorText: passwordError,
          onChanged: (_) => onPasswordChanged(),
          suffixIcon: EyelashIcon(
            isObscured: obscurePassword,
            onTap: onToggleObscurePassword,
          ),
        ),
        if (passwordText.isNotEmpty) ...[
          const SizedBox(height: 8),
          PasswordStrengthBar(
            password: passwordText,
            strings: strings,
            isDark: isDark,
          ),
        ],
        const SizedBox(height: 18),
        CustomAuthField(
          label: strings.confirmNewPassword,
          controller: confirmPasswordController,
          obscureText: obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => onSubmit(),
          validator: (value) => FormValidators.matches(
            passwordController,
            value,
            emptyMessage: strings.passwordRequired,
            mismatchMessage: strings.passwordsDoNotMatch,
          ),
          errorText: confirmPasswordError,
          onChanged: (_) => onConfirmPasswordChanged(),
          suffixIcon: EyelashIcon(
            isObscured: obscureConfirmPassword,
            onTap: onToggleObscureConfirmPassword,
          ),
        ),
        const SizedBox(height: 32),
        ForgotPasswordActionButton(
          onPressed: onSubmit,
          label: strings.saveNewPassword,
          isDark: isDark,
          isLoading: isLoading,
        ),
      ],
    );
  }
}
