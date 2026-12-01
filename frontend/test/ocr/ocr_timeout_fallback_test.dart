import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/features/ocr/models/ocr_element.dart';
import 'package:eye_lens/features/ocr/services/ocr_service.dart';

void main() {
  const imageSize = Size(1000, 1200);

  OcrResult resultWithText(String text) => OcrResult(
    fullText: text,
    elements: const [],
    imageSize: imageSize,
    documentData: null,
    formattedResult: null,
    rawLinesCount: 1,
    rawLines: const [],
  );

  group('resolveTimeoutFallback', () {
    test('memakai hasil pass1 bila sudah berisi teks', () {
      final fallback = OcrService.resolveTimeoutFallback(
        resultWithText('DORONG'),
      );
      expect(fallback.hasFailure, isFalse);
      expect(fallback.fullText, 'DORONG');
    });

    test('tetap gagal bila pass1 kosong', () {
      final fallback = OcrService.resolveTimeoutFallback(resultWithText(''));
      expect(fallback.hasFailure, isTrue);
      expect(fallback.failureType, OcrFailureType.timeout);
    });

    test('tetap gagal bila pass1 berisi spasi saja', () {
      final fallback = OcrService.resolveTimeoutFallback(
        resultWithText('  \n '),
      );
      expect(fallback.hasFailure, isTrue);
      expect(fallback.failureType, OcrFailureType.timeout);
    });

    test('tetap gagal bila pass1 tidak pernah selesai', () {
      final fallback = OcrService.resolveTimeoutFallback(null);
      expect(fallback.hasFailure, isTrue);
      expect(fallback.failureType, OcrFailureType.timeout);
    });
  });
}
