import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/services/auth/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int networkCallCount;
  late AuthService staticAuth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    networkCallCount = 0;
    final mockClient = MockClient((request) async {
      networkCallCount++;
      return http.Response('{"message":"should not be called"}', 500);
    });
    staticAuth = AuthService(client: mockClient, staticLogin: true);
  });

  test(
    'login statis langsung berhasil tanpa input dan tanpa HTTP request',
    () async {
      final result = await staticAuth.login(email: '', password: '');

      expect(networkCallCount, 0);
      expect(result['access_token'], isNotEmpty);
      final session = await staticAuth.getSession();
      expect(session, isNotNull);
      expect(session!.userId, 1);
      expect(await staticAuth.validateSession(), SessionValidation.valid);
    },
  );

  test('register, forgot password, change password, dan logout berjalan statis offline', () async {
    await staticAuth.register(
      email: '',
      password: '',
      passwordConfirmation: '',
    );
    expect(await staticAuth.getSession(), isNotNull);

    final msg = await staticAuth.requestPasswordReset('');
    expect(msg, isNotEmpty);

    final resetToken = await staticAuth.verifyResetCode(email: '', code: '');
    expect(resetToken, isNotEmpty);

    final changeMsg = await staticAuth.changePassword(
      currentPassword: '',
      password: '',
      passwordConfirmation: '',
    );
    expect(changeMsg, isNotEmpty);

    await staticAuth.resetPassword(
      email: '',
      resetToken: resetToken,
      password: '',
      passwordConfirmation: '',
    );
    expect(await staticAuth.getSession(), isNull);

    await staticAuth.login(email: 'demo@eyelens.app', password: '');
    await staticAuth.logout();
    expect(await staticAuth.getSession(), isNull);
    expect(await staticAuth.validateSession(), SessionValidation.noSession);
    expect(networkCallCount, 0);
  });
}
