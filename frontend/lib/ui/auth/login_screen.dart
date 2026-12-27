import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/auth/forgot_password_screen.dart';
import 'package:eye_lens/ui/auth/register_screen.dart';
import 'package:eye_lens/ui/auth/widgets/auth_header.dart';
import 'package:eye_lens/ui/auth/widgets/login_form.dart';
import 'package:eye_lens/ui/home/home_screen.dart';
import 'package:eye_lens/utils/context_extensions.dart';
import 'package:eye_lens/utils/error_message.dart';

/// Layar masuk pengguna dengan email & kata sandi.
///
/// Alur Startup & Auth (Langkah 3 dari 5):
/// 1. `main.dart` -> 2. [SplashScreen] -> 3. [LoginScreen] *(di sini)* -> 4. [AuthProvider] -> 5. [AuthService]
class LoginScreen extends StatefulWidget {
  final bool sessionExpired;

  const LoginScreen({super.key, this.sessionExpired = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();

  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (!widget.sessionExpired) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.showSnack(
        AppStrings.of(context, listen: false).sessionExpired,
        backgroundColor: Colors.red,
      );
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool _validate() =>
      AuthService.isStaticLogin || (_formKey.currentState?.validate() ?? false);

  Future<void> _onLoginPressed() async {
    if (!_validate() || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      await _authService.login(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      await context.read<AuthProvider>().refresh();
      if (!mounted) return;
      context.navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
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
              LoginForm(
                formKey: _formKey,
                emailController: _emailController,
                passwordController: _passwordController,
                emailFocus: _emailFocus,
                passwordFocus: _passwordFocus,
                obscurePassword: _obscurePassword,
                isLoading: _isLoading,
                isDark: isDark,
                strings: AppStrings.of(context),
                onToggleObscure: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                onForgotPassword: () => context.navigator.push(
                  MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
                ),
                onRegister: () => context.navigator.push(
                  MaterialPageRoute(builder: (_) => const RegisterScreen()),
                ),
                onSubmit: _onLoginPressed,
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
