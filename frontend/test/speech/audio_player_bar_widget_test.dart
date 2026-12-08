import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/speech/screen/widgets/audio_player_bar.dart';

void main() {
  Widget buildBar({
    bool isPreparing = false,
    double? prepareProgress,
    bool isPlaying = false,
    double progress = 0.0,
    Duration currentPosition = Duration.zero,
    Duration totalDuration = Duration.zero,
    ValueChanged<double>? onSeekChanged,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: AudioPlayerBar(
          isTextView: true,
          isDark: false,
          cursorColorEnabled: true,
          highlightColor: Colors.blue,
          progress: progress,
          currentPosition: currentPosition,
          totalDuration: totalDuration,
          isPreparing: isPreparing,
          prepareProgress: prepareProgress,
          onSeekChanged: onSeekChanged ?? (_) {},
          selectedLanguage: 'Auto',
          activeLanguageCode: 'id-ID',
          onLanguageTap: () {},
          onRewind: () {},
          isPlaying: isPlaying,
          onPlayPause: () {},
          onForward: () {},
          speed: 1.0,
          onSpeedTap: () {},
          bottomPadding: 0,
        ),
      ),
    );
  }

  group('AudioPlayerBar', () {
    testWidgets('menampilkan indikator persiapan dan --:-- saat sintesis', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildBar(isPreparing: true, prepareProgress: 0.4),
      );

      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('--:--'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
    });

    testWidgets('menampilkan durasi asli MM:SS dan slider aktif saat siap', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildBar(
          isPreparing: false,
          isPlaying: true,
          progress: 0.5,
          currentPosition: const Duration(seconds: 30),
          totalDuration: const Duration(minutes: 1),
        ),
      );

      expect(find.text('00:30'), findsOneWidget);
      expect(find.text('01:00'), findsOneWidget);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNotNull);
      expect(slider.value, 0.5);
    });
  });
}
