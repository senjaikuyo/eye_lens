import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/utils/error_message.dart';
import 'package:eye_lens/core/utils/form_validators.dart';
import 'package:eye_lens/features/auth/logic/auth_service.dart';
import 'package:eye_lens/core/widgets/custom_auth_field.dart';
import 'package:eye_lens/core/widgets/eyelash_icon.dart';
import 'package:eye_lens/core/widgets/password_strength_bar.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  final FocusNode _confirmPasswordFocus = FocusNode();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final AuthService _authService = AuthService();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    if (AuthService.isStaticLogin) return true;
    return _formKey.currentState?.validate() ?? false;
  }

  Future<void> _onRegisterPressed(AppStrings strings) async {
    if (!_validate() || _isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      await _authService.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        passwordConfirmation: _confirmPasswordController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.registerSuccess),
          backgroundColor: AppColors.black,
          duration: const Duration(seconds: 2),
        ),
      );
      Navigator.of(context).pop();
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

  void _onLoginTap() {
    Navigator.of(context).pop();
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
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 50),
                Center(
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: 140,
                    color: isDark ? Colors.white : null,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 48),
                CustomAuthField(
                  label: strings.name,
                  controller: _nameController,
                  focusNode: _nameFocus,
                  keyboardType: TextInputType.name,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                  validator: (value) =>
                      FormValidators.required(value, strings.nameRequired),
                ),
                const SizedBox(height: 18),
                CustomAuthField(
                  label: strings.email,
                  controller: _emailController,
                  focusNode: _emailFocus,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                  validator: (value) =>
                      FormValidators.email(value, strings.emailInvalid),
                ),
                const SizedBox(height: 18),
                CustomAuthField(
                  label: strings.password,
                  controller: _passwordController,
                  focusNode: _passwordFocus,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _confirmPasswordFocus.requestFocus(),
                  onChanged: (_) => setState(() {}),
                  validator: (value) => FormValidators.passwordComplex(
                    value,
                    emptyMessage: strings.passwordRequired,
                    complexityMessage: strings.passwordComplexityRequirements,
                  ),
                  suffixIcon: EyelashIcon(
                    isObscured: _obscurePassword,
                    onTap: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                ),
                if (_passwordController.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  PasswordStrengthBar(
                    password: _passwordController.text,
                    strings: strings,
                    isDark: isDark,
                  ),
                ],
                const SizedBox(height: 18),
                CustomAuthField(
                  label: strings.confirmPassword,
                  controller: _confirmPasswordController,
                  focusNode: _confirmPasswordFocus,
                  obscureText: _obscureConfirmPassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _onRegisterPressed(strings),
                  validator: (value) => FormValidators.matches(
                    _passwordController,
                    value,
                    emptyMessage: strings.passwordRequired,
                    mismatchMessage: strings.passwordsDoNotMatch,
                  ),
                  suffixIcon: EyelashIcon(
                    isObscured: _obscureConfirmPassword,
                    onTap: () {
                      setState(() {
                        _obscureConfirmPassword = !_obscureConfirmPassword;
                      });
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: _onLoginTap,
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
                      onTap: _isLoading
                          ? null
                          : () => _onRegisterPressed(strings),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 140,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? Colors.white : AppColors.black,
                            width: 1.2,
                          ),
                        ),
                        child: Center(
                          child: _isLoading
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.black,
                                  ),
                                )
                              : Text(
                                  strings.register,
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white
                                        : AppColors.black,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
