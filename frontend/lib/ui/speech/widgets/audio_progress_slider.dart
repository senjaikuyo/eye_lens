import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/services/speech/audio_word_timeline.dart';

/// Slider progres pemutaran audio lengkap dengan label waktu berjalan dan total durasi (MM:SS).
class AudioProgressSlider extends StatelessWidget {
  final bool isLightContainer;
  final bool cursorColorEnabled;
  final Color highlightColor;
  final double progress;
  final Duration currentPosition;
  final Duration totalDuration;
  final bool isPreparing;
  final double? prepareProgress;
  final ValueChanged<double>? onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double>? onSeekEnd;

  const AudioProgressSlider({
    super.key,
    required this.isLightContainer,
    required this.cursorColorEnabled,
    required this.highlightColor,
    required this.progress,
    required this.currentPosition,
    required this.totalDuration,
    this.isPreparing = false,
    this.prepareProgress,
    this.onSeekStart,
    required this.onSeekChanged,
    this.onSeekEnd,
  });

  Widget _buildTimeLabel(String text, Color color, Alignment alignment) {
    return SizedBox(
      width: 48,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          textAlign: alignment == Alignment.centerRight
              ? TextAlign.right
              : TextAlign.left,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sliderActiveColor = cursorColorEnabled
        ? highlightColor
        : (isLightContainer ? AppColors.black : Colors.white);
    final sliderInactiveColor = isLightContainer
        ? const Color(0xFFD0D7DE)
        : Colors.white.withValues(alpha: 0.35);
    final timeTextColor = isLightContainer ? AppColors.black : Colors.white;
    final currentLabel = AudioWordTimeline.formatDuration(currentPosition);
    final hasKnownDuration = totalDuration > Duration.zero;
    final totalLabel = isPreparing && !hasKnownDuration
        ? '--:--'
        : AudioWordTimeline.formatDuration(totalDuration);
    final clampedProgress = isPreparing
        ? (prepareProgress ?? 0.0).clamp(0.0, 1.0)
        : progress.clamp(0.0, 1.0);
    final dimmedActive = sliderActiveColor.withValues(alpha: 0.5);

    return Row(
      children: [
        _buildTimeLabel(currentLabel, timeTextColor, Alignment.centerLeft),
        Expanded(
          child: Semantics(
            label: isPreparing ? 'Menyiapkan audio' : 'Posisi audio',
            value: isPreparing
                ? (prepareProgress != null
                      ? '${(prepareProgress! * 100).round()} persen'
                      : 'Memuat')
                : '$currentLabel dari $totalLabel',
            child: SliderTheme(
              data: SliderThemeData(
                thumbColor: isPreparing ? dimmedActive : sliderActiveColor,
                activeTrackColor: isPreparing
                    ? dimmedActive
                    : sliderActiveColor,
                inactiveTrackColor: sliderInactiveColor,
                disabledThumbColor: dimmedActive,
                disabledActiveTrackColor: dimmedActive,
                disabledInactiveTrackColor: sliderInactiveColor,
                trackHeight: 4.0,
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: isPreparing ? 4 : 7,
                  disabledThumbRadius: 4,
                ),
                overlayShape: SliderComponentShape.noOverlay,
              ),
              child: Slider(
                value: clampedProgress,
                onChangeStart: isPreparing ? null : onSeekStart,
                onChanged: isPreparing ? null : onSeekChanged,
                onChangeEnd: isPreparing ? null : onSeekEnd,
              ),
            ),
          ),
        ),
        _buildTimeLabel(totalLabel, timeTextColor, Alignment.centerRight),
      ],
    );
  }
}
