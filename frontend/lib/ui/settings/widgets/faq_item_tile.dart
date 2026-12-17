import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Item akordeon pertanyaan & jawaban pada [FaqScreen].
class FaqItemTile extends StatelessWidget {
  final String question;
  final String answer;
  final bool isDark;
  final bool isExpanded;
  final ValueChanged<bool> onExpansionChanged;

  const FaqItemTile({
    super.key,
    required this.question,
    required this.answer,
    required this.isDark,
    required this.isExpanded,
    required this.onExpansionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: context.theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        onExpansionChanged: onExpansionChanged,
        trailing: Icon(
          isExpanded
              ? Icons.keyboard_arrow_down_rounded
              : Icons.chevron_right_rounded,
          color: isDark ? Colors.white : Colors.black,
          size: 28,
        ),
        title: Text(
          question,
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.black,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, bottom: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                answer,
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFFB0B0C3)
                      : const Color(0xFF555555),
                  fontSize: 18,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
