import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/register_screen.dart';
import 'package:eye_lens/ui/auth/widgets/forgot_password_otp_step.dart';
import 'package:eye_lens/ui/auth/widgets/register_email_step.dart';
import 'package:eye_lens/ui/auth/widgets/register_form.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Alur 3 langkah Register OTP: Email -> OTP -> Data Akun', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/register/send-otp')) {
        return http.Response(jsonEncode({'message': 'OTP terkirim'}), 200);
      }
      if (request.url.path.endsWith('/register/verify-otp')) {
        return http.Response(
          jsonEncode({'registration_token': 'reg-tok-99'}),
          200,
        );
      }
      if (request.url.path.endsWith('/register')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['registration_token'], 'reg-tok-99');
        expect(body.containsKey('name'), isFalse);
        return http.Response(
          jsonEncode({
            'access_token': 'tok-abc',
            'user': {'id': 2, 'email': 'siti@eyelens.test'},
          }),
          201,
        );
      }
      return http.Response('{}', 404);
    });

    final authService = AuthService(client: client, staticLogin: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
        ],
        child: MaterialApp(home: RegisterScreen(authService: authService)),
      ),
    );
    await tester.pump();

    // Langkah 1: Email
    expect(find.byType(RegisterEmailStep), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'siti@eyelens.test');
    await tester.tap(find.text('Kirim Kode'));
    await tester.pumpAndSettle();

    // Langkah 2: OTP (pakai ulang ForgotPasswordOtpStep)
    expect(find.byType(ForgotPasswordOtpStep), findsOneWidget);
    final otpFields = find.byType(TextField);
    expect(otpFields, findsNWidgets(6));
    for (var i = 0; i < 6; i++) {
      await tester.enterText(otpFields.at(i), '${i + 1}');
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // Langkah 3: Lengkapi Data Akun
    expect(find.byType(RegisterForm), findsOneWidget);
    expect(find.text('siti@eyelens.test'), findsOneWidget);
  });
}
