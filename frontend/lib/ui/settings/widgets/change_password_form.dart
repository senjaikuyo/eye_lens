import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/shared/custom_auth_field.dart';
import 'package:eye_lens/ui/shared/eyelash_icon.dart';
import 'package:eye_lens/ui/shared/password_strength_bar.dart';
import 'package:eye_lens/utils/context_extensions.dart';
import 'package:eye_lens/utils/form_validators.dart';

/// Form input kata sandi saat ini, kata sandi baru, konfirmasi, dan dialog sukses
/// untuk [ChangePasswordScreen].
class ChangePasswordForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController currentController;
  final TextEditingController newController;
  final TextEditingController confirmController;
  final FocusNode currentFocus;
  final FocusNode newFocus;
  final FocusNode confirmFocus;
  final bool obscureCurrent;
  final bool obscureNew;
  final bool obscureConfirm;
  final bool isLoading;
  final bool isDark;
  final AppStrings strings;
  final VoidCallback onToggleCurrent;
  final VoidCallback onToggleNew;
  final VoidCallback onToggleConfirm;
  final VoidCallback onNewPasswordChanged;
  final VoidCallback onSubmit;

  const ChangePasswordForm({
    super.key,
    required this.formKey,
    required this.currentController,
    required this.newController,
    required this.confirmController,
    required this.currentFocus,
    required this.newFocus,
    required this.confirmFocus,
    required this.obscureCurrent,
    required this.obscureNew,
    required this.obscureConfirm,
    required this.isLoading,
    required this.isDark,
    required this.strings,
    required this.onToggleCurrent,
    required this.onToggleNew,
    required this.onToggleConfirm,
    required this.onNewPasswordChanged,
    required this.onSubmit,
  });

  static Future<void> showSuccessDialog(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              strings.passwordUpdatedSuccess,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white : AppColors.black,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? Colors.white : AppColors.black,
                foregroundColor: isDark ? Colors.black : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 10,
                ),
              ),
              onPressed: () {
                dialogContext.navigator.pop();
                context.navigator.pop();
              },
              child: Text(
                strings.ok,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : AppColors.black;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          _buildHeader(context, fg),
          const SizedBox(height: 32),
          CustomAuthField(
            label: strings.currentPassword,
            controller: currentController,
            focusNode: currentFocus,
            obscureText: obscureCurrent,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => newFocus.requestFocus(),
            validator: (v) =>
                FormValidators.required(v, strings.currentPasswordRequired),
            suffixIcon: EyelashIcon(
              isObscured: obscureCurrent,
              onTap: onToggleCurrent,
            ),
          ),
          const SizedBox(height: 20),
          CustomAuthField(
            label: strings.newPassword,
            controller: newController,
            focusNode: newFocus,
            obscureText: obscureNew,
            textInputAction: TextInputAction.next,
            onFieldSubmitted: (_) => confirmFocus.requestFocus(),
            onChanged: (_) => onNewPasswordChanged(),
            validator: (v) =>
                FormValidators.passwordComplex(
                  v,
                  emptyMessage: strings.passwordRequired,
                  complexityMessage: strings.passwordComplexityRequirements,
                ) ??
                FormValidators.differentFrom(
                  currentController,
                  v,
                  strings.newPasswordSameAsOld,
                ),
            suffixIcon: EyelashIcon(
              isObscured: obscureNew,
              onTap: onToggleNew,
            ),
          ),
          if (newController.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            PasswordStrengthBar(
              password: newController.text,
              strings: strings,
              isDark: isDark,
            ),
          ],
          const SizedBox(height: 20),
          CustomAuthField(
            label: strings.confirmPassword,
            controller: confirmController,
            focusNode: confirmFocus,
            obscureText: obscureConfirm,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit(),
            validator: (v) => FormValidators.matches(
              newController,
              v,
              emptyMessage: strings.passwordRequired,
              mismatchMessage: strings.passwordsDoNotMatch,
            ),
            suffixIcon: EyelashIcon(
              isObscured: obscureConfirm,
              onTap: onToggleConfirm,
            ),
          ),
          const SizedBox(height: 36),
          _buildUpdateButton(fg),
          const SizedBox(height: 36),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Color fg) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFD9D9D9),
            shape: BoxShape.circle,
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: () => context.navigator.pop(),
            icon: Icon(Icons.arrow_back_rounded, color: fg, size: 22),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            strings.changePassword,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUpdateButton(Color fg) {
    final bg = isDark ? const Color(0xFF1E1E1E) : AppColors.white;
    return Center(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onSubmit,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(minWidth: 130, minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: fg, width: 1.2),
            ),
            alignment: Alignment.center,
            child: isLoading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: fg,
                    ),
                  )
                : Text(
                    strings.update,
                    style: TextStyle(
                      color: fg,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
