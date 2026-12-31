import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

    test('server yang tidak membalas dihentikan pada batas waktu', () async {
      final service = GeminiOcrApiService(
        client: MockClient((request) => Completer<http.Response>().future),
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
        timeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        service.recognizeImage(testImage),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('sambungan awal tanpa token dan tanpa foto', () async {
      final requests = <http.Request>[];
      final service = GeminiOcrApiService(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('', 200);
        }),
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      await service.warmUp();

      expect(requests.single.method, 'HEAD');
      expect(requests.single.url.toString(), 'https://eyelens.test/up');
      expect(requests.single.headers.containsKey('Authorization'), isFalse);
      expect(requests.single.bodyBytes, isEmpty);
    });

    test('sambungan awal yang gagal tidak melempar galat', () async {
      final service = GeminiOcrApiService(
        client: MockClient((request) async {
          throw http.ClientException('tidak tersambung');
        }),
        baseUrlProvider: () async => testBaseUrl,
        sessionProvider: () async => testSession(),
      );

      await expectLater(service.warmUp(), completes);
    });

    test('unggahan memakai sambungan yang sudah dibuka', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final ports = <int>[];
      server.listen((request) async {
        ports.add(request.connectionInfo!.remotePort);
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({'status': 'success', 'text': 'HALO'}),
        );
        await request.response.close();
      });
      final client = http.Client();
      final service = GeminiOcrApiService(
        client: client,
        baseUrlProvider: () async => 'http://127.0.0.1:${server.port}/api',
        sessionProvider: () async => testSession(),
      );

      await service.warmUp();
      final result = await service.recognizeImage(testImage);

      expect(result.text, 'HALO');
      expect(ports, hasLength(2));
      expect(ports[1], ports[0]);

      client.close();
      await server.close(force: true);
    });
  });
}
