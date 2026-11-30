import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/features/auth/logic/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      AuthService.tokenKey: 'token-123',
    });
    await AuthService.setBaseUrl('http://test.local/api');
  });

  group('AuthService.changePassword', () {
    test('mengirim PUT ke /api/change-password dengan token dan body yang benar', () async {
      var method = '';
      var path = '';
      String? authorization;
      Map<String, dynamic>? body;

      final mockClient = MockClient((request) async {
        method = request.method;
        path = request.url.path;
        authorization = request.headers['Authorization'];
        body = jsonDecode(request.body) as Map<String, dynamic>;

        return http.Response(
          jsonEncode({'message': 'Kata sandi berhasil diperbarui.'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final message = await AuthService(client: mockClient).changePassword(
        currentPassword: 'OldPassword123!',
        password: 'NewPassword2026@!',
        passwordConfirmation: 'NewPassword2026@!',
      );

      expect(method, 'PUT');
      expect(path, '/api/change-password');
      expect(authorization, 'Bearer token-123');
      expect(body, {
        'current_password': 'OldPassword123!',
        'password': 'NewPassword2026@!',
        'password_confirmation': 'NewPassword2026@!',
      });
      expect(message, 'Kata sandi berhasil diperbarui.');
    });

    test('menampilkan pesan validasi dari server saat 422', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'message': 'Validation error',
            'errors': {
              'current_password': ['Kata sandi saat ini tidak cocok.'],
            },
          }),
          422,
          headers: {'content-type': 'application/json'},
        );
      });

      expect(
        () => AuthService(client: mockClient).changePassword(
          currentPassword: 'WrongPassword123!',
          password: 'NewPassword2026@!',
          passwordConfirmation: 'NewPassword2026@!',
        ),
        throwsA(
          predicate(
            (e) => e.toString().contains('Kata sandi saat ini tidak cocok.'),
          ),
        ),
      );
    });

    test('menampilkan pesan sesi berakhir dan menghapus token saat 401', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Unauthenticated.'}),
          401,
          headers: {'content-type': 'application/json'},
        );
      });

      Object? thrown;

      try {
        await AuthService(client: mockClient).changePassword(
          currentPassword: 'OldPassword123!',
          password: 'NewPassword2026@!',
          passwordConfirmation: 'NewPassword2026@!',
        );
      } catch (error) {
        thrown = error;
      }

      expect(thrown.toString(), contains('Sesi Anda telah berakhir'));
      expect(await AuthService().getToken(), isNull);
    });

    test('menampilkan pesan cooldown dari server saat 429', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'message': 'Mohon tunggu 45 detik sebelum meminta kode baru.'}),
          429,
          headers: {'content-type': 'application/json'},
        );
      });

      expect(
        () => AuthService(client: mockClient).changePassword(
          currentPassword: 'OldPassword123!',
          password: 'NewPassword2026@!',
          passwordConfirmation: 'NewPassword2026@!',
        ),
        throwsA(
          predicate((e) => e.toString().contains('Mohon tunggu 45 detik')),
        ),
      );
    });
  });
}
