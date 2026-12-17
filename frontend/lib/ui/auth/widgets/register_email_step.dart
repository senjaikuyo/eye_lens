import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_header_widgets.dart';
import 'package:eye_lens/ui/shared/custom_auth_field.dart';
import 'package:eye_lens/utils/form_validators.dart';

/// Langkah 1 registrasi OTP: input email untuk menerima kode 6 digit.
/// Gaya & komponen konsisten dengan [ForgotPasswordEmailStep].
class RegisterEmailStep extends StatelessWidget {
  final AppStrings strings;
  final bool isDark;
  final bool isLoading;
  final TextEditingController emailController;
  final String? emailError;
  final VoidCallback onEmailChanged;
  final VoidCallback onSubmit;
  final VoidCallback onLoginTap;

  const RegisterEmailStep({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isLoading,
    required this.emailController,
    required this.emailError,
    required this.onEmailChanged,
    required this.onSubmit,
    required this.onLoginTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.register,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.white : AppColors.black,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          strings.registerEmailStepDesc,
          style: TextStyle(
            fontSize: 18,
            color: isDark ? Colors.white70 : Colors.black87,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 32),
        CustomAuthField(
          label: strings.email,
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => onSubmit(),
          validator: (v) => FormValidators.email(v, strings.emailInvalid),
          errorText: emailError,
          onChanged: (_) => onEmailChanged(),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: onLoginTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                strings.alreadyHaveAccount,
                style: const TextStyle(
                  color: AppColors.linkBlue,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        ForgotPasswordActionButton(
          onPressed: onSubmit,
          label: strings.sendCode,
          isDark: isDark,
          isLoading: isLoading,
        ),
      ],
    );
  }
}
