import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/services/auth/auth_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuthService Register OTP Tests', () {
    test(
      'sendRegisterOtp mengirim email dan mengembalikan pesan sukses',
      () async {
        String? capturedPath;
        Map<String, dynamic>? capturedBody;

        final client = MockClient((request) async {
          capturedPath = request.url.path;
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'message': 'Kode verifikasi telah dikirim ke email Anda.',
            }),
            200,
          );
        });

        final service = AuthService(client: client, staticLogin: false);
        final msg = await service.sendRegisterOtp('  baru@eyelens.test  ');

        expect(capturedPath, endsWith('/register/send-otp'));
        expect(capturedBody?['email'], 'baru@eyelens.test');
        expect(msg, contains('Kode verifikasi'));
      },
    );

    test('sendRegisterOtp menampilkan pesan cooldown saat 429', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Too Many Requests', 'retry_after': 45}),
          429,
        ),
      );

      final service = AuthService(client: client, staticLogin: false);
      await expectLater(
        () => service.sendRegisterOtp('baru@eyelens.test'),
        throwsA(predicate((e) => e.toString().contains('45 detik'))),
      );
    });

    test('verifyRegisterOtp mengembalikan registration_token', () async {
      final client = MockClient((request) async {
        expect(request.url.path, endsWith('/register/verify-otp'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['email'], 'baru@eyelens.test');
        expect(body['code'], '123456');
        return http.Response(
          jsonEncode({'registration_token': 'reg-token-xyz'}),
          200,
        );
      });

      final service = AuthService(client: client, staticLogin: false);
      final token = await service.verifyRegisterOtp(
        email: 'baru@eyelens.test',
        code: '123456',
      );
      expect(token, 'reg-token-xyz');
    });

    test('register mengirim registration_token saat disediakan', () async {
      Map<String, dynamic>? capturedBody;
      final client = MockClient((request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'access_token': 'tok-123',
            'user': {'id': 7, 'email': 'baru@eyelens.test'},
          }),
          201,
        );
      });

      final service = AuthService(client: client, staticLogin: false);
      await service.register(
        email: 'baru@eyelens.test',
        password: 'Password1!',
        passwordConfirmation: 'Password1!',
        registrationToken: 'reg-token-xyz',
      );

      expect(capturedBody?['registration_token'], 'reg-token-xyz');
      expect(capturedBody?.containsKey('name'), isFalse);
      expect(await service.getToken(), 'tok-123');
    });
  });
}
