import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';

/// Konten header & input teks masukan pengguna untuk [FeedbackDialog].
class FeedbackFormContent extends StatelessWidget {
  final TextEditingController controller;
  final AppStrings strings;
  final bool isDark;
  final bool isSubmitting;
  final String? errorMessage;

  const FeedbackFormContent({
    super.key,
    required this.controller,
    required this.strings,
    required this.isDark,
    required this.isSubmitting,
    required this.errorMessage,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? const Color(0xFF555555)
        : const Color(0xFFCCCCCC);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              TextField(
                controller: controller,
                maxLines: 4,
                maxLength: 5000,
                enabled: !isSubmitting,
                cursorColor: isDark ? Colors.white : Colors.black,
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.black,
                  fontSize: 18,
                ),
                decoration: InputDecoration(
                  hintText: strings.feedbackHint,
                  hintStyle: TextStyle(
                    color: isDark
                        ? const Color(0xFF777777)
                        : const Color(0xFFAAAAAA),
                    fontSize: 18,
                  ),
                  counterText: '',
                  contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                ),
              ),
              Positioned(
                right: 14,
                bottom: 12,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, value, _) => Text(
                    '${value.text.length}/5000',
                    style: TextStyle(
                      color: isDark
                          ? const Color(0xFF777777)
                          : const Color(0xFF999999),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              errorMessage!,
              style: const TextStyle(
                color: Color(0xFFD8224E),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
