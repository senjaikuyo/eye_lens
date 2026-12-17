import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/models/text_formatter_models.dart';

/// Item tampilan satu paragraf terformat dengan sorotan kata aktif dan interaksi ketuk per kata.
class HighlightedParagraphItem extends StatelessWidget {
  final GlobalKey itemKey;
  final FormattedParagraph paragraph;
  final bool isActiveParagraph;
  final int currentCharIndex;
  final int totalChars;
  final double fontSize;
  final bool cursorColorEnabled;
  final Color highlightColor;
  final bool isDark;
  final bool isHighContrast;
  final ValueChanged<double> onProgressChanged;
  final ValueChanged<int>? onCharIndexChanged;
  final ValueChanged<int>? onWordTap;

  const HighlightedParagraphItem({
    super.key,
    required this.itemKey,
    required this.paragraph,
    required this.isActiveParagraph,
    required this.currentCharIndex,
    required this.totalChars,
    required this.fontSize,
    required this.cursorColorEnabled,
    required this.highlightColor,
    required this.isDark,
    required this.isHighContrast,
    required this.onProgressChanged,
    this.onCharIndexChanged,
    this.onWordTap,
  });

  String _separatorBetweenWords(FormattedWord prevWord, FormattedWord word) {
    final localStart = prevWord.endIndex - paragraph.startIndex;
    final localEnd = word.startIndex - paragraph.startIndex;
    if (localStart >= 0 && localEnd >= localStart && localEnd <= paragraph.text.length) {
      if (paragraph.text.substring(localStart, localEnd).contains('\n')) return '\n';
    }
    return ' ';
  }

  InlineSpan _buildWordSpan(FormattedWord word, bool isActive) {
    final baseTextColor = isDark ? Colors.white : AppColors.black;

    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () {
          if (onWordTap != null) {
            onWordTap!(word.startIndex);
            return;
          }
          onCharIndexChanged?.call(word.startIndex);
          if (totalChars > 0) onProgressChanged(word.startIndex / totalChars);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(
            horizontal: isActive ? 4.0 : 1.0,
            vertical: isActive ? 2.0 : 0.0,
          ),
          decoration: BoxDecoration(
            color: isActive ? highlightColor : Colors.transparent,
            borderRadius: BorderRadius.circular(4.0),
            border: isActive && isHighContrast
                ? Border.all(color: isDark ? Colors.white : Colors.black, width: 1.5)
                : null,
          ),
          child: Text(
            word.text,
            style: TextStyle(
              fontSize: fontSize,
              height: 1.5,
              color: isActive ? Colors.white : baseTextColor,
              fontWeight: isHighContrast
                  ? FontWeight.w800
                  : (isActive ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseTextColor = isDark ? Colors.white : AppColors.black;

    return Semantics(
      label: paragraph.text,
      child: Container(
        key: itemKey,
        padding: EdgeInsets.symmetric(
          horizontal: paragraph.isListItem ? 8.0 : 4.0,
          vertical: 4.0,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: isActiveParagraph && cursorColorEnabled
              ? highlightColor.withValues(alpha: 0.08)
              : Colors.transparent,
        ),
        child: RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: fontSize,
              height: 1.5,
              color: baseTextColor,
              fontWeight: isHighContrast ? FontWeight.w700 : FontWeight.w500,
            ),
            children: [
              for (int wIdx = 0; wIdx < paragraph.words.length; wIdx++) ...[
                if (wIdx > 0)
                  TextSpan(
                    text: _separatorBetweenWords(
                      paragraph.words[wIdx - 1],
                      paragraph.words[wIdx],
                    ),
                  ),
                _buildWordSpan(
                  paragraph.words[wIdx],
                  cursorColorEnabled &&
                      isActiveParagraph &&
                      currentCharIndex >= paragraph.words[wIdx].startIndex &&
                      currentCharIndex <= paragraph.words[wIdx].endIndex,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Item tampilan satu baris teks fallback saat hasil format paragraf tidak tersedia.
class HighlightedFallbackLineItem extends StatelessWidget {
  final GlobalKey itemKey;
  final String line;
  final bool isActive;
  final double fontSize;
  final bool cursorColorEnabled;
  final Color highlightColor;
  final bool isDark;
  final bool isHighContrast;
  final VoidCallback onTap;

  const HighlightedFallbackLineItem({
    super.key,
    required this.itemKey,
    required this.line,
    required this.isActive,
    required this.fontSize,
    required this.cursorColorEnabled,
    required this.highlightColor,
    required this.isDark,
    required this.isHighContrast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = isDark ? Colors.white : AppColors.black;
    final styledText = AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      style: TextStyle(
        color: cursorColorEnabled && isActive ? Colors.white : baseColor,
        fontSize: fontSize,
        height: 1.35,
        fontWeight: cursorColorEnabled
            ? (isHighContrast ? FontWeight.w900 : (isActive ? FontWeight.w700 : FontWeight.w600))
            : (isHighContrast ? FontWeight.w800 : FontWeight.w600),
      ),
      child: Text(line),
    );

    if (!cursorColorEnabled) {
      return Container(
        key: itemKey,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: styledText,
      );
    }

    return GestureDetector(
      key: itemKey,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.symmetric(horizontal: isActive ? 12 : 4, vertical: isActive ? 8 : 4),
        decoration: BoxDecoration(
          color: isActive ? highlightColor : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isActive && isHighContrast
              ? Border.all(color: isDark ? Colors.white : Colors.black, width: 2.0)
              : null,
          boxShadow: isActive
              ? [BoxShadow(color: highlightColor.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2))]
              : null,
        ),
        child: styledText,
      ),
    );
  }
}
