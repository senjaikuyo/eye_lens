import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/ui/shared/app_icons.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Item akordeon pertanyaan, jawaban, dan tombol pembaca suara pada [FaqScreen].
class FaqItemTile extends StatelessWidget {
  final String question;
  final String answer;
  final bool isDark;
  final bool isExpanded;
  final bool isSpeaking;
  final String speakLabel;
  final String stopLabel;
  final ValueChanged<bool> onExpansionChanged;
  final VoidCallback onToggleSpeak;

  const FaqItemTile({
    super.key,
    required this.question,
    required this.answer,
    required this.isDark,
    required this.isExpanded,
    required this.isSpeaking,
    required this.speakLabel,
    required this.stopLabel,
    required this.onExpansionChanged,
    required this.onToggleSpeak,
  });

  @override
  Widget build(BuildContext context) {
    final fg = isDark ? Colors.white : AppColors.black;
    return Theme(
      data: context.theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        onExpansionChanged: onExpansionChanged,
        trailing: Icon(
          isExpanded ? AppIcons.expand : AppIcons.chevronForward,
          color: fg,
          size: 28,
        ),
        title: Text(
          question,
          style: TextStyle(
            color: fg,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 20, bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                answer,
                style: TextStyle(
                  color: isDark
                      ? AppColors.darkPhotoFallbackIcon
                      : AppColors.darkControlBorder,
                  fontSize: 18,
                  height: 1.45,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 20, bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onToggleSpeak,
                style: TextButton.styleFrom(foregroundColor: fg),
                icon: Icon(
                  isSpeaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                  size: 26,
                ),
                label: Text(
                  isSpeaking ? stopLabel : speakLabel,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
