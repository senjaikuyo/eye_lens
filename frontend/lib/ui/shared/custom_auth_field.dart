import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';

class CustomAuthField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;
  final AutovalidateMode autovalidateMode;
  final EdgeInsets scrollPadding;
  final String? errorText;

  const CustomAuthField({
    super.key,
    required this.label,
    this.controller,
    this.focusNode,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.suffixIcon,
    this.onChanged,
    this.onFieldSubmitted,
    this.validator,
    this.autovalidateMode = AutovalidateMode.onUserInteraction,
    this.scrollPadding = const EdgeInsets.only(bottom: 140),
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<DisplayPreferencesProvider>();
    final isDark = themeProvider.isDark(context);
    final isHighContrast = themeProvider.isHighContrast;

    return FormField<String>(
      initialValue: controller?.text ?? '',
      autovalidateMode: autovalidateMode,
      validator: (value) => validator?.call(controller?.text ?? value),
      builder: (field) {
        // Error dari luar (mis. pesan server) diprioritaskan, lalu error
        // hasil validator FormField.
        final effectiveError = (errorText != null && errorText!.isNotEmpty)
            ? errorText
            : field.errorText;
        final hasError = effectiveError != null && effectiveError.isNotEmpty;

        final borderColor = hasError
            ? const Color(0xFFEF4444)
            : (isHighContrast
                  ? (isDark ? Colors.white : Colors.black)
                  : (isDark
                        ? const Color(0xFF383838)
                        : AppColors.greyDarkBorder));

        final borderWidth = hasError
            ? (isHighContrast ? 2.2 : 1.4)
            : (isHighContrast ? 2.0 : 0.9);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: isDark ? AppColors.white : AppColors.textPrimary,
                fontSize: 19,
                fontWeight: isHighContrast ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : AppColors.greyLight,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: borderColor, width: borderWidth),
              ),
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                obscureText: obscureText,
                keyboardType: keyboardType,
                textInputAction: textInputAction,
                scrollPadding: scrollPadding,
                onChanged: (value) {
                  field.didChange(value);
                  onChanged?.call(value);
                },
                onSubmitted: onFieldSubmitted,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                cursorColor: isDark ? Colors.white : Colors.black,
                style: TextStyle(
                  color: isDark ? AppColors.white : AppColors.textPrimary,
                  fontSize: 19,
                  fontWeight: isHighContrast
                      ? FontWeight.w600
                      : FontWeight.w500,
                ),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  suffixIcon: suffixIcon != null
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [suffixIcon!],
                        )
                      : null,
                ),
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Row(
                  children: [
                    const Icon(
                      AppIcons.error,
                      color: Color(0xFFEF4444),
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        effectiveError,
                        style: TextStyle(
                          color: const Color(0xFFEF4444),
                          fontSize: 15,
                          fontWeight: isHighContrast
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
