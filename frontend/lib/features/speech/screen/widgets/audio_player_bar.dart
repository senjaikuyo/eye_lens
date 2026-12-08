import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/features/speech/logic/audio_word_timeline.dart';

class AudioPlayerBar extends StatelessWidget {
  final bool isTextView;
  final bool isDark;
  final bool cursorColorEnabled;
  final Color highlightColor;
  final double progress;
  final Duration currentPosition;
  final Duration totalDuration;
  final ValueChanged<double>? onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double>? onSeekEnd;
  final String selectedLanguage;
  final String? activeLanguageCode;
  final VoidCallback onLanguageTap;
  final VoidCallback onRewind;
  final bool isPlaying;
  final bool isPreparing;
  final double? prepareProgress;
  final VoidCallback onPlayPause;
  final VoidCallback onForward;
  final double speed;
  final VoidCallback onSpeedTap;
  final double bottomPadding;

  const AudioPlayerBar({
    super.key,
    required this.isTextView,
    required this.isDark,
    required this.cursorColorEnabled,
    required this.highlightColor,
    required this.progress,
    required this.currentPosition,
    required this.totalDuration,
    this.onSeekStart,
    required this.onSeekChanged,
    this.onSeekEnd,
    required this.selectedLanguage,
    this.activeLanguageCode,
    required this.onLanguageTap,
    required this.onRewind,
    required this.isPlaying,
    this.isPreparing = false,
    this.prepareProgress,
    required this.onPlayPause,
    required this.onForward,
    required this.speed,
    required this.onSpeedTap,
    required this.bottomPadding,
  });

  @override
  Widget build(BuildContext context) {
    final isLightContainer = isTextView && !isDark;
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

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: bottomPadding + 18,
      ),
      decoration: BoxDecoration(
        color: isTextView
            ? (isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF4F4F6))
            : Colors.black.withValues(alpha: 0.35),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Progress Slider dengan tampilan detik (MM:SS)
          Row(
            children: [
              SizedBox(
                width: 48,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    currentLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: timeTextColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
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
                      thumbColor: isPreparing
                          ? sliderActiveColor.withValues(alpha: 0.5)
                          : sliderActiveColor,
                      activeTrackColor: isPreparing
                          ? sliderActiveColor.withValues(alpha: 0.5)
                          : sliderActiveColor,
                      inactiveTrackColor: sliderInactiveColor,
                      disabledThumbColor: sliderActiveColor.withValues(
                        alpha: 0.5,
                      ),
                      disabledActiveTrackColor: sliderActiveColor.withValues(
                        alpha: 0.5,
                      ),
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
              SizedBox(
                width: 48,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    totalLabel,
                    maxLines: 1,
                    softWrap: false,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: timeTextColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Controls Row: Flag | 10s Rewind | Play/Pause | 10s Forward | Speed
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Flag / Language Mode Button
              Semantics(
                button: true,
                label: selectedLanguage == 'Auto'
                    ? 'Bahasa bacaan otomatis'
                    : 'Bahasa bacaan $selectedLanguage',
                child: GestureDetector(
                  onTap: onLanguageTap,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        ClipOval(
                          child: Image.asset(
                            _resolveFlagAsset(),
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                          ),
                        ),
                        if (selectedLanguage == 'Auto')
                          Positioned(
                            bottom: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.black.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'AUTO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // 10s Rewind Button
              GestureDetector(
                onTap: onRewind,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.replay_10_rounded,
                      color: Colors.black,
                      size: 30,
                    ),
                  ),
                ),
              ),

              // Play / Pause Button
              Semantics(
                button: true,
                label: isPreparing
                    ? 'Menyiapkan audio'
                    : (isPlaying ? 'Jeda audio' : 'Putar audio'),
                child: GestureDetector(
                  onTap: onPlayPause,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: isPreparing
                          ? SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                value: (prepareProgress != null &&
                                        prepareProgress! > 0.0 &&
                                        prepareProgress! < 1.0)
                                    ? prepareProgress
                                    : null,
                                strokeWidth: 3.2,
                                color: Colors.black,
                              ),
                            )
                          : Icon(
                              isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.black,
                              size: 38,
                            ),
                    ),
                  ),
                ),
              ),

              // 10s Fast Forward Button
              GestureDetector(
                onTap: onForward,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.forward_10_rounded,
                      color: Colors.black,
                      size: 30,
                    ),
                  ),
                ),
              ),

              // Speed Toggle Button
              GestureDetector(
                onTap: onSpeedTap,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${speed == 1.0 ? '1' : speed.toString()}x',
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _resolveFlagAsset() {
    if (selectedLanguage == 'English') {
      return 'assets/images/flag_usa.png';
    }
    if (selectedLanguage == 'Indonesia') {
      return 'assets/images/flag_indonesia.png';
    }
    final isActiveEnglish =
        activeLanguageCode?.toLowerCase().startsWith('en') ?? false;
    return isActiveEnglish
        ? 'assets/images/flag_usa.png'
        : 'assets/images/flag_indonesia.png';
  }
}
