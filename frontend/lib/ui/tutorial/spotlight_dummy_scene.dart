import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/speech/widgets/audio_player_bar.dart';
import 'package:eye_lens/ui/speech/widgets/speech_mode_toggle_button.dart';
import 'package:eye_lens/ui/speech/widgets/speech_top_action_bar.dart';

/// Kunci target langkah tutorial di layar dummy.
class SpotlightDummyKeys {
  final previewImage = GlobalKey();
  final selectFrame = GlobalKey();
  final modeToggle = GlobalKey();
  final textResult = GlobalKey();
  final appearance = GlobalKey();
  final player = GlobalKey();
}

/// Adegan dummy tutorial langkah preview/pilih/pindah/Aa/player.
/// Memakai komponen asli EyeLens sebisa mungkin, inert (tidak mengubah
/// alur/state aplikasi), hanya tampil di bawah overlay tutorial.
class SpotlightDummyScene extends StatelessWidget {
  final int stepIndex;
  final SpotlightDummyKeys keys;
  final AppStrings strings;
  final bool isDark;

  const SpotlightDummyScene({
    super.key,
    required this.stepIndex,
    required this.keys,
    required this.strings,
    required this.isDark,
  });

  static const _dummyBg = Color(0xFFD8C3A5);

  Widget _dummyImage({bool framed = false}) {
    return Container(
      key: framed ? keys.selectFrame : keys.previewImage,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      decoration: BoxDecoration(
        color: _dummyBg,
        borderRadius: BorderRadius.circular(12),
        border: framed ? Border.all(color: Colors.black, width: 3) : null,
      ),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'hello',
              style: TextStyle(
                color: Colors.black,
                fontFamily: 'serif',
                fontSize: 44,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            Text(
              'Hola!',
              style: TextStyle(
                color: Colors.black,
                fontFamily: 'serif',
                fontSize: 44,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            Text(
              'konnichiwa',
              style: TextStyle(
                color: Colors.black,
                fontFamily: 'serif',
                fontSize: 40,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _textResult() {
    return Text(
      'hello\nHola!\nkonnichiwa',
      key: keys.textResult,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black,
        fontSize: 34,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
    );
  }

  Widget _topBar(double top, {required bool textPhase}) {
    return Positioned(
      top: top + 10,
      left: 16,
      right: 16,
      child: SpeechTopActionBar(
        isDark: isDark,
        strings: strings,
        showAppearanceButton: textPhase,
        onBackPressed: () {},
        onAppearancePressed: () {},
        onSettingsTap: () {},
        onFeedbackTap: () {},
        onFaqTap: () {},
        usedOnlineOcr: true,
        appearanceButtonKey: keys.appearance,
      ),
    );
  }

  Widget _toggle(double bottom, {required bool textPhase}) {
    return Positioned(
      right: 20,
      bottom: bottom + 148,
      child: KeyedSubtree(
        key: keys.modeToggle,
        child: SpeechModeToggleButton(isTextView: textPhase, onToggle: () {}),
      ),
    );
  }

  Widget _player(double bottom, {required bool textPhase}) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: KeyedSubtree(
        key: keys.player,
        child: AudioPlayerBar(
          isTextView: textPhase,
          isDark: isDark,
          cursorColorEnabled: true,
          highlightColor: Colors.black,
          progress: 0,
          currentPosition: Duration.zero,
          totalDuration: const Duration(seconds: 42),
          onSeekChanged: (_) {},
          selectedLanguage: 'Auto',
          onLanguageTap: () {},
          onRewind: () {},
          isPlaying: false,
          onPlayPause: () {},
          onForward: () {},
          speed: 1,
          onSpeedTap: () {},
          bottomPadding: bottom,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    // Langkah 5-7 (indeks 4-6): layar preview gambar utuh seperti mode
    // gambar asli (top bar, foto, toggle T, player), latar hitam. Tombol
    // pindah teks/gambar dijelaskan masih di halaman preview ini.
    // Langkah 8-10 (indeks 7-9): layar hasil teks utuh.
    final imagePhase = stepIndex <= 6;
    return IgnorePointer(
      child: Container(
        color: imagePhase
            ? Colors.black
            : (isDark ? Colors.black : Colors.white),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imagePhase)
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: padding.top + 64,
                    left: 28,
                    right: 28,
                    bottom: padding.bottom + 140,
                  ),
                  child: Center(child: _dummyImage(framed: stepIndex == 5)),
                ),
              )
            else
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: padding.top + 80,
                    left: 28,
                    right: 28,
                    bottom: 160,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: _textResult(),
                  ),
                ),
              ),
            _topBar(padding.top, textPhase: !imagePhase),
            _toggle(padding.bottom, textPhase: !imagePhase),
            _player(padding.bottom, textPhase: !imagePhase),
          ],
        ),
      ),
    );
  }
}
