import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/settings/widgets/change_password_form.dart';
import 'package:eye_lens/utils/context_extensions.dart';
import 'package:eye_lens/utils/error_message.dart';

/// Layar ganti kata sandi untuk pengguna yang sedang masuk.
/// Dipakai dari: [SettingsScreen]. Terhubung ke: [AuthService].
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  final _currentFocus = FocusNode();
  final _newFocus = FocusNode();
  final _confirmFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    _currentFocus.dispose();
    _newFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  bool _validate() =>
      AuthService.isStaticLogin || (_formKey.currentState?.validate() ?? false);

  Future<void> _onUpdatePressed(AppStrings strings, bool isDark) async {
    if (_isLoading || !_validate()) return;
    setState(() => _isLoading = true);

    try {
      await _authService.changePassword(
        currentPassword: _currentController.text,
        password: _newController.text,
        passwordConfirmation: _confirmController.text,
      );
      if (!mounted) return;
      await ChangePasswordForm.showSuccessDialog(
        context,
        strings: strings,
        isDark: isDark,
      );
    } catch (e) {
      if (mounted) context.showSnack(readableError(e), backgroundColor: Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final strings = AppStrings.of(context);

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ChangePasswordForm(
            formKey: _formKey,
            currentController: _currentController,
            newController: _newController,
            confirmController: _confirmController,
            currentFocus: _currentFocus,
            newFocus: _newFocus,
            confirmFocus: _confirmFocus,
            obscureCurrent: _obscureCurrent,
            obscureNew: _obscureNew,
            obscureConfirm: _obscureConfirm,
            isLoading: _isLoading,
            isDark: isDark,
            strings: strings,
            onToggleCurrent: () =>
                setState(() => _obscureCurrent = !_obscureCurrent),
            onToggleNew: () => setState(() => _obscureNew = !_obscureNew),
            onToggleConfirm: () =>
                setState(() => _obscureConfirm = !_obscureConfirm),
            onNewPasswordChanged: () => setState(() {}),
            onSubmit: () => _onUpdatePressed(strings, isDark),
          ),
        ),
      ),
    );
  }
}
