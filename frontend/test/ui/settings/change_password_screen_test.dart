import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/settings/change_password_screen.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/shared/eyelash_icon.dart';
import 'package:eye_lens/ui/shared/password_strength_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const strings = AppStrings(isIndonesian: true);
  const oldPassword = 'LamaSekali123!';
  const newPassword = 'BaruSekali2026@';

  late List<http.Request> requests;

  setUp(() async {
    requests = [];
    SharedPreferences.setMockInitialValues({AuthService.tokenKey: 'token-123'});
    await AuthService.setBaseUrl('http://test.local/api');
  });

  /// Membuka layar dari halaman awal agar tombol kembali bisa diuji.
  Future<void> withScreen(
    WidgetTester tester,
    Future<void> Function() body, {
    int status = 200,
    Map<String, dynamic> response = const {'message': 'Berhasil.'},
  }) {
    return http.runWithClient(
      () async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => LanguageProvider()),
              ChangeNotifierProvider(
                create: (_) => DisplayPreferencesProvider(),
              ),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ChangePasswordScreen(),
                      ),
                    ),
                    child: const Text('buka'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('buka'));
        await tester.pumpAndSettle();
        await body();
      },
      () => MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(response),
          status,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  }

  Future<void> fill(
    WidgetTester tester, {
    String current = oldPassword,
    String next = newPassword,
    String confirm = newPassword,
  }) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), current);
    await tester.enterText(fields.at(1), next);
    await tester.enterText(fields.at(2), confirm);
    await tester.pump();
  }

  Future<void> tapSubmit(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Perbarui'));
    await tester.tap(find.text('Perbarui'));
  }

  Future<void> submit(WidgetTester tester) async {
    await tapSubmit(tester);
    await tester.pumpAndSettle();
  }

  testWidgets('form kosong ditolak tanpa memanggil server', (tester) async {
    await withScreen(tester, () async {
      await submit(tester);

      expect(find.text(strings.currentPasswordRequired), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('kata sandi baru yang sama dengan lama ditolak', (tester) async {
    await withScreen(tester, () async {
      await fill(tester, next: oldPassword, confirm: oldPassword);
      await submit(tester);

      expect(find.text(strings.newPasswordSameAsOld), findsOneWidget);
      expect(requests, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  testWidgets('konfirmasi yang tidak cocok ditolak', (tester) async {
    await withScreen(tester, () async {
      await fill(tester, confirm: '${newPassword}x');
      await submit(tester);

      expect(find.text(strings.passwordsDoNotMatch), findsOneWidget);
      expect(requests, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  testWidgets('berhasil: kirim ke server, tampilkan dialog, OK menutup layar', (
    tester,
  ) async {
    await withScreen(tester, () async {
      await fill(tester);
      expect(find.byType(PasswordStrengthBar), findsOneWidget);
      await tapSubmit(tester);
      // Indikator loading tetap berputar di belakang dialog, jadi
      // pumpAndSettle tidak akan pernah selesai di titik ini.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(requests.single.method, 'PUT');
      expect(requests.single.url.path, '/api/change-password');
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.byType(ChangePasswordScreen), findsNothing);
      expect(find.text('buka'), findsOneWidget);
    });
  });

  testWidgets('pesan dari server ditampilkan saat ditolak', (tester) async {
    await withScreen(
      tester,
      () async {
        await fill(tester);
        await submit(tester);

        expect(
          find.textContaining('Kata sandi saat ini tidak cocok.'),
          findsOneWidget,
        );
        expect(find.byType(ChangePasswordScreen), findsOneWidget);
      },
      status: 422,
      response: const {
        'message': 'Validation error',
        'errors': {
          'current_password': ['Kata sandi saat ini tidak cocok.'],
        },
      },
    );
  });

  testWidgets('ikon mata membuka dan menutup isi kata sandi', (tester) async {
    await withScreen(tester, () async {
      bool obscured(int index) => tester
          .widget<EditableText>(find.byType(EditableText).at(index))
          .obscureText;

      for (var i = 0; i < 3; i++) {
        expect(obscured(i), isTrue);
        await tester.tap(find.byType(EyelashIcon).at(i));
        await tester.pump();
        expect(obscured(i), isFalse);
      }
    });
  });

  testWidgets('tombol kembali menutup layar', (tester) async {
    await withScreen(tester, () async {
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      expect(find.byType(ChangePasswordScreen), findsNothing);
    });
  });
}
