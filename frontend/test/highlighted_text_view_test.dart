import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eye_lens/features/speech/screen/widgets/highlighted_text_view.dart';
import 'package:eye_lens/features/speech/logic/text_formatter.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

void main() {
  testWidgets(
    'HighlightedTextView menampilkan paragraf dan merespon klik kata',
    (WidgetTester tester) async {
      const raw =
          'Paragraf pertama terdiri dari beberapa kata.\n\nParagraf kedua.';
      final formatted = TextFormatter.formatRawText(raw);

      double updatedProgress = 0.0;
      int updatedCharIndex = -1;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HighlightedTextView(
                text: formatted.fullText,
                formattedResult: formatted,
                currentCharIndex: 0,
                fontSize: 24.0,
                cursorColorEnabled: true,
                highlightColor: Colors.blue,
                isDark: false,
                isHighContrast: false,
                progress: 0.0,
                onProgressChanged: (p) => updatedProgress = p,
                onCharIndexChanged: (idx) => updatedCharIndex = idx,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Pastikan kata-kata ter-render di layar
      expect(find.text('Paragraf'), findsNWidgets(2));
      expect(find.text('pertama'), findsOneWidget);
      expect(find.text('kedua.'), findsOneWidget);

      // Ketuk kata 'pertama'
      await tester.tap(find.text('pertama'));
      await tester.pumpAndSettle();

      expect(updatedCharIndex, greaterThanOrEqualTo(0));
      expect(updatedProgress, greaterThanOrEqualTo(0.0));
    },
  );

  testWidgets(
    'HighlightedTextView mempertahankan newline di dalam paragraf yang sama',
    (WidgetTester tester) async {
      final doc = OcrDocumentData(
        blocks: [
          OcrBlockData(
            text: '2',
            boundingBox: const Rect.fromLTWH(20, 100, 18, 22),
            lines: const [
              OcrLineData(
                text: '2',
                boundingBox: Rect.fromLTWH(20, 100, 18, 22),
              ),
            ],
          ),
          OcrBlockData(
            text: 'AIR TAHU',
            boundingBox: const Rect.fromLTWH(70, 100, 120, 22),
            lines: const [
              OcrLineData(
                text: 'AIR TAHU',
                boundingBox: Rect.fromLTWH(70, 100, 120, 22),
              ),
            ],
          ),
          OcrBlockData(
            text: 'Rp 24,000',
            boundingBox: const Rect.fromLTWH(260, 100, 110, 22),
            lines: const [
              OcrLineData(
                text: 'Rp 24,000',
                boundingBox: Rect.fromLTWH(260, 100, 110, 22),
              ),
            ],
          ),
          OcrBlockData(
            text: 'AIR TAHU DINGIN',
            boundingBox: const Rect.fromLTWH(100, 128, 180, 22),
            lines: const [
              OcrLineData(
                text: 'AIR TAHU DINGIN',
                boundingBox: Rect.fromLTWH(100, 128, 180, 22),
              ),
            ],
          ),
        ],
        rawText: '',
      );
      final formatted = TextFormatter.format(doc);
      expect(formatted.paragraphs.length, 1);
      expect(
        formatted.paragraphs.single.text,
        '2 AIR TAHU Rp 24,000\nAIR TAHU DINGIN',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HighlightedTextView(
                text: formatted.fullText,
                formattedResult: formatted,
                currentCharIndex: 0,
                fontSize: 22.0,
                cursorColorEnabled: true,
                highlightColor: Colors.blue,
                isDark: false,
                isHighContrast: false,
                progress: 0.0,
                onProgressChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final richText = tester.widget<RichText>(find.byType(RichText).first);
      final rootSpan = richText.text as TextSpan;
      final separators = rootSpan.children!
          .whereType<TextSpan>()
          .map((span) => span.text)
          .toList();
      expect(separators, contains('\n'));
    },
  );
}
