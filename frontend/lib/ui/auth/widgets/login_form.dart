import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/custom_auth_field.dart';
import 'package:eye_lens/ui/shared/eyelash_icon.dart';
import 'package:eye_lens/utils/form_validators.dart';

/// Form input email, kata sandi, tautan bantu, dan tombol masuk pada [LoginScreen].
class LoginForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final FocusNode emailFocus;
  final FocusNode passwordFocus;
  final bool obscurePassword;
  final bool isLoading;
  final bool isDark;
  final AppStrings strings;
  final VoidCallback onToggleObscure;
  final VoidCallback onForgotPassword;
  final VoidCallback onRegister;
  final VoidCallback onSubmit;

  const LoginForm({
    super.key,
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.emailFocus,
    required this.passwordFocus,
    required this.obscurePassword,
    required this.isLoading,
    required this.isDark,
    required this.strings,
    required this.onToggleObscure,
    required this.onForgotPassword,
    required this.onRegister,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit(),
            validator: (v) => FormValidators.passwordMinLength(
              v,
              6,
              emptyMessage: strings.passwordRequired,
              tooShortMessage: strings.passwordTooShort,
            ),
            suffixIcon: EyelashIcon(
              isObscured: obscurePassword,
              onTap: onToggleObscure,
            ),
          ),
          const SizedBox(height: 8),
          _buildLinksRow(),
          const SizedBox(height: 36),
          _buildSubmitButton(),
        ],
      ),
    );
  }

  Widget _buildLinksRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: GestureDetector(
            onTap: onForgotPassword,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                strings.forgotPasswordQuestion,
                style: const TextStyle(
                  color: AppColors.linkBlue,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: GestureDetector(
            onTap: onRegister,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                strings.haventRegistered,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppColors.linkBlue,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    final fg = isDark ? Colors.white : AppColors.black;
    return Center(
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
                      strings.login,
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
    );
  }
}
