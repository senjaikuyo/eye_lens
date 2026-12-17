import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/custom_auth_field.dart';
import 'package:eye_lens/ui/shared/eyelash_icon.dart';
import 'package:eye_lens/ui/shared/password_strength_bar.dart';
import 'package:eye_lens/utils/form_validators.dart';

/// Form pendaftaran akun baru (nama, email, sandi + indikator kekuatan, konfirmasi).
/// Dipakai oleh: [RegisterScreen].
class RegisterForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final FocusNode nameFocus;
  final FocusNode emailFocus;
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
  final VoidCallback onLoginTap;
  final VoidCallback onSubmit;

  const RegisterForm({
    super.key,
    required this.formKey,
    required this.nameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.nameFocus,
    required this.emailFocus,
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
    required this.onLoginTap,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : AppColors.black;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomAuthField(
            label: strings.name,
            controller: nameController,
            focusNode: nameFocus,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => emailFocus.requestFocus(),
            validator: (v) => FormValidators.required(v, strings.nameRequired),
          ),
          const SizedBox(height: 18),
          CustomAuthField(
            label: strings.email,
            controller: emailController,
            focusNode: emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => passwordFocus.requestFocus(),
            validator: (v) => FormValidators.email(v, strings.emailInvalid),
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
          const SizedBox(height: 8),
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
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 36),
          Center(
            child: Material(
              color: isDark ? const Color(0xFF1E1E1E) : AppColors.white,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: isLoading ? null : onSubmit,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 140,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: fg, width: 1.2),
                  ),
                  child: Center(
                    child: isLoading
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: fg,
                            ),
                          )
                        : Text(
                            strings.register,
                            style: TextStyle(
                              color: fg,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
