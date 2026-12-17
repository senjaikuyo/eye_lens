import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/settings/widgets/faq_item_tile.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Layar daftar pertanyaan yang sering diajukan (FAQ).
/// Dipakai dari: [SettingsScreen], [SpeechScreen].
class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  final Set<int> _expandedIndices = {};

  void _toggleExpanded(int index, bool expanded) {
    setState(() {
      if (expanded) {
        _expandedIndices.add(index);
      } else {
        _expandedIndices.remove(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final strings = AppStrings.of(context);
    final faqList = strings.faqItems;

    return Scaffold(
      backgroundColor: isDark ? AppColors.black : AppColors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF2A2A2A)
                          : const Color(0xFFD9D9D9),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => context.navigator.pop(),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: isDark ? Colors.white : Colors.black,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      strings.faq,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white : AppColors.black,
                        fontSize: 29,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: ListView.separated(
                itemCount: faqList.length,
                separatorBuilder: (_, _) => Divider(
                  color: isDark
                      ? const Color(0xFF333333)
                      : const Color(0xFF222222),
                  thickness: 0.8,
                  height: 1,
                ),
                itemBuilder: (_, index) {
                  final item = faqList[index];
                  return FaqItemTile(
                    question: item['q'] ?? '',
                    answer: item['a'] ?? '',
                    isDark: isDark,
                    isExpanded: _expandedIndices.contains(index),
                    onExpansionChanged: (v) => _toggleExpanded(index, v),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
