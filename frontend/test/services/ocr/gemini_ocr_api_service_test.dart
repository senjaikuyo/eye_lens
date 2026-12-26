import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:eye_lens/models/auth_session.dart';
import 'package:eye_lens/services/ocr/gemini_ocr_api_service.dart';

void main() {
  const testToken = 'test-token-123';
  const testBaseUrl = 'https://eyelens.test/api';
  const testImage = [1, 2, 3, 4, 5];

  AuthSession? testSession() =>
      const AuthSession(token: testToken, user: {'id': 1});

  group('GeminiOcrApiService', () {
    test('berhasil mengirim gambar dan menerima teks OCR', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), '$testBaseUrl/ocr/online');
        expect(request.headers['Authorization'], 'Bearer $testToken');
        expect(request.headers['Accept'], 'application/json');

        final bodyText = String.fromCharCodes(request.bodyBytes);

        expect(bodyText, contains('name="image"'));
        expect(bodyText, contains('ocr_image.jpg'));

        return http.Response(
          jsonEncode({
            'status': 'success',
            'text': 'PERFUMED SPRAY\nCOOLING FRESH',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      final result = await service.recognizeImage(testImage);

      expect(result.text, 'PERFUMED SPRAY\nCOOLING FRESH');
      expect(result.lines, isEmpty);

      client.close();
    });

    test('mengurai lines berkoordinat, kotak invalid dikosongkan', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'success',
            'text': '15\nMCDERMOTT\nRusak',
            'lines': [
              {
                'text': '15',
                'box': [520, 344, 644, 620],
              },
              {
                'text': 'MCDERMOTT',
                'box': [805, 358, 830, 603],
              },
              {
                'text': 'Rusak',
                'box': [900, 100, 800, 200],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      final result = await service.recognizeImage(testImage);

      expect(result.lines, hasLength(3));
      expect(result.lines[0].box, [520, 344, 644, 620]);
      expect(result.lines[1].text, 'MCDERMOTT');
      expect(result.lines[2].text, 'Rusak');
      expect(result.lines[2].box, isNull);

      client.close();
    });

    test('gagal jika sesi pengguna tidak tersedia', () async {
      final service = GeminiOcrApiService(
        client: MockClient((request) async {
          fail('Request tidak seharusnya dikirim.');
        }),
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => null,
      );

      expect(
        () => service.recognizeImage(testImage),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Sesi pengguna tidak valid'),
          ),
        ),
      );
    });

    test('gagal jika server mengembalikan status 502', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'message': 'Gemini API gagal'}), 502);
      });

      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      expect(
        () => service.recognizeImage(testImage),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Gemini API gagal'),
          ),
        ),
      );

      client.close();
    });

    test('gagal jika respons JSON tidak valid', () async {
      final client = MockClient((request) async {
        return http.Response('Invalid JSON', 200);
      });

      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      expect(
        () => service.recognizeImage(testImage),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('bukan JSON yang valid'),
          ),
        ),
      );

      client.close();
    });

    test('gagal jika struktur respons tidak sesuai', () async {
      final client = MockClient((request) async {
        return http.Response(jsonEncode({'status': 'failed'}), 200);
      });

      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      expect(
        () => service.recognizeImage(testImage),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Respons OCR online tidak valid'),
          ),
        ),
      );

      client.close();
    });
  });
}
