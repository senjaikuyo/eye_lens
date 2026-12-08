import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/utils/error_message.dart';
import 'package:eye_lens/core/utils/form_validators.dart';
import 'package:eye_lens/core/widgets/custom_auth_field.dart';
import 'package:eye_lens/core/widgets/eyelash_icon.dart';
import 'package:eye_lens/core/widgets/password_strength_bar.dart';
import 'package:eye_lens/features/auth/logic/auth_service.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final TextEditingController _currentPasswordController =
      TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final FocusNode _currentPasswordFocus = FocusNode();
  final FocusNode _newPasswordFocus = FocusNode();
  final FocusNode _confirmPasswordFocus = FocusNode();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  final AuthService _authService = AuthService();
  bool _isLoading = false;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _currentPasswordFocus.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    if (AuthService.isStaticLogin) return true;
    return _formKey.currentState?.validate() ?? false;
  }

  Future<void> _onUpdatePressed(AppStrings strings, bool isDark) async {
    if (_isLoading) return;
    if (!_validate()) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.changePassword(
        currentPassword: _currentPasswordController.text,
        password: _newPasswordController.text,
        passwordConfirmation: _confirmPasswordController.text,
      );
      if (!mounted) return;
      await _showSuccessDialog(strings, isDark);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(readableError(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showSuccessDialog(AppStrings strings, bool isDark) {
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
                Navigator.of(dialogContext).pop(); // Tutup dialog
                Navigator.of(context).pop(); // Kembali ke Pengaturan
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final strings = AppStrings.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),

                // Header: Back Button + "Change Password"
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2A2A2A)
                            : const Color(0xFFD9D9D9),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: isDark ? Colors.white : Colors.black,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        strings.changePassword,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark ? Colors.white : AppColors.black,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 32),

                // 1. Current Password
                CustomAuthField(
                  label: strings.currentPassword,
                  controller: _currentPasswordController,
                  focusNode: _currentPasswordFocus,
                  obscureText: _obscureCurrent,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _newPasswordFocus.requestFocus(),
                  validator: (value) => FormValidators.required(
                    value,
                    strings.currentPasswordRequired,
                  ),
                  suffixIcon: EyelashIcon(
                    isObscured: _obscureCurrent,
                    onTap: () {
                      setState(() {
                        _obscureCurrent = !_obscureCurrent;
                      });
                    },
                  ),
                ),

                const SizedBox(height: 20),

                // 2. New Password
                CustomAuthField(
                  label: strings.newPassword,
                  controller: _newPasswordController,
                  focusNode: _newPasswordFocus,
                  obscureText: _obscureNew,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _confirmPasswordFocus.requestFocus(),
                  onChanged: (_) => setState(() {}),
                  validator: (value) =>
                      FormValidators.passwordComplex(
                        value,
                        emptyMessage: strings.passwordRequired,
                        complexityMessage:
                            strings.passwordComplexityRequirements,
                      ) ??
                      FormValidators.differentFrom(
                        _currentPasswordController,
                        value,
                        strings.newPasswordSameAsOld,
                      ),
                  suffixIcon: EyelashIcon(
                    isObscured: _obscureNew,
                    onTap: () {
                      setState(() {
                        _obscureNew = !_obscureNew;
                      });
                    },
                  ),
                ),
                if (_newPasswordController.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  PasswordStrengthBar(
                    password: _newPasswordController.text,
                    strings: strings,
                    isDark: isDark,
                  ),
                ],

                const SizedBox(height: 20),

                // 3. Confirm Password
                CustomAuthField(
                  label: strings.confirmPassword,
                  controller: _confirmPasswordController,
                  focusNode: _confirmPasswordFocus,
                  obscureText: _obscureConfirm,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _onUpdatePressed(strings, isDark),
                  validator: (value) => FormValidators.matches(
                    _newPasswordController,
                    value,
                    emptyMessage: strings.passwordRequired,
                    mismatchMessage: strings.passwordsDoNotMatch,
                  ),
                  suffixIcon: EyelashIcon(
                    isObscured: _obscureConfirm,
                    onTap: () {
                      setState(() {
                        _obscureConfirm = !_obscureConfirm;
                      });
                    },
                  ),
                ),

                const SizedBox(height: 36),

                // Update Button (Outlined pill, centered)
                Center(
                  child: Material(
                    color: isDark ? const Color(0xFF1E1E1E) : AppColors.white,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: () => _onUpdatePressed(strings, isDark),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 130,
                          minHeight: 52,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 36,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E1E1E)
                              : AppColors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? Colors.white : AppColors.black,
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: _isLoading
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.black,
                                ),
                              )
                            : Text(
                                strings.update,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.black,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
