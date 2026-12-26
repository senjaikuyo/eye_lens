
import 'package:flutter/material.dart';

import 'package:eye_lens/ui/shared/app_icons.dart';

class OfflineModeAlertBanner extends StatelessWidget {
  final bool isVisible;
  final double bottomPadding;
  final VoidCallback onSwitchToOffline;
  final VoidCallback onClose;
  final bool isDark;

  const OfflineModeAlertBanner({
    super.key,
    required this.isVisible,
    required this.bottomPadding,
    required this.onSwitchToOffline,
    required this.onClose,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!isVisible) return const SizedBox.shrink();

    final theme = Theme.of(context);

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomPadding + 224,
      child: Material(
        color: isDark
            ? const Color(0xFF493817)
            : const Color(0xFFFFE7A3),
        borderRadius: BorderRadius.circular(12),
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.wifi_off_rounded,
                    size: 28,
                    color: Color(0xFF9A6500),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Koneksi internet tidak terdeteksi',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mode otomatis membutuhkan koneksi internet. '
                          'Ganti ke mode offline untuk melanjutkan.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: onClose,
                    icon: const Icon(AppIcons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onSwitchToOffline,
                  child: const Text('Ganti ke Offline'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
