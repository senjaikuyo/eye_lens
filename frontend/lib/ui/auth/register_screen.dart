import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/widgets/auth_header.dart';
import 'package:eye_lens/ui/auth/widgets/register_form.dart';
import 'package:eye_lens/utils/context_extensions.dart';
import 'package:eye_lens/utils/error_message.dart';

/// Layar pendaftaran akun baru. Dipakai dari: [LoginScreen] -> [AuthService].
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  @override
  void dispose() {
    for (final c in [_nameController, _emailController, _passwordController, _confirmPasswordController]) {
      c.dispose();
    }
    for (final f in [_nameFocus, _emailFocus, _passwordFocus, _confirmPasswordFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  bool _validate() =>
      AuthService.isStaticLogin || (_formKey.currentState?.validate() ?? false);

  Future<void> _onRegisterPressed(AppStrings strings) async {
    if (!_validate() || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      await _authService.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        passwordConfirmation: _confirmPasswordController.text,
      );
      if (!mounted) return;
      context.showSnack(
        strings.registerSuccess,
        backgroundColor: AppColors.black,
        duration: const Duration(seconds: 2),
      );
      context.navigator.pop();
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
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthHeader(isDark: isDark),
              const SizedBox(height: 48),
              RegisterForm(
                formKey: _formKey,
                nameController: _nameController,
                emailController: _emailController,
                passwordController: _passwordController,
                confirmPasswordController: _confirmPasswordController,
                nameFocus: _nameFocus,
                emailFocus: _emailFocus,
                passwordFocus: _passwordFocus,
                confirmPasswordFocus: _confirmPasswordFocus,
                obscurePassword: _obscurePassword,
                obscureConfirmPassword: _obscureConfirm,
                isLoading: _isLoading,
                isDark: isDark,
                strings: strings,
                onPasswordChanged: () => setState(() {}),
                onTogglePassword: () => setState(() => _obscurePassword = !_obscurePassword),
                onToggleConfirm: () => setState(() => _obscureConfirm = !_obscureConfirm),
                onLoginTap: () => context.navigator.pop(),
                onSubmit: () => _onRegisterPressed(strings),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
