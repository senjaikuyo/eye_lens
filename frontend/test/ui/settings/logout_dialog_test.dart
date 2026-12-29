import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/widgets/logout_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const strings = AppStrings(isIndonesian: true);
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');

  late List<http.Request> requests;
  late List<String> network;

  setUp(() async {
    requests = [];
    network = ['wifi'];
    SharedPreferences.setMockInitialValues({AuthService.tokenKey: 'token-123'});
    await AuthService.setBaseUrl('http://test.local/api');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, (call) async => network);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivity, null);
  });

  Future<void> withDialog(
    WidgetTester tester,
    Future<void> Function() body, {
    bool isDark = false,
  }) {
    return http.runWithClient(
      () async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(create: (_) => AuthProvider()),
              ChangeNotifierProvider(create: (_) => LanguageProvider()),
              ChangeNotifierProvider(
                create: (_) => DisplayPreferencesProvider(),
              ),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => LogoutDialog.show(
                      context,
                      strings: strings,
                      isDark: isDark,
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
        return http.Response('{}', 200);
      }),
    );
  }

  testWidgets('offline: hanya memberi tahu dan sesi tetap ada', (tester) async {
    network = ['none'];

    await withDialog(tester, () async {
      expect(find.text(strings.logOutOfflineMessage), findsOneWidget);
      expect(find.text(strings.logOut), findsNothing);

      await tester.tap(find.text(strings.ok));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(requests, isEmpty);
      expect(await AuthService().getToken(), 'token-123');
    });
  });

  testWidgets('batal: tidak keluar', (tester) async {
    await withDialog(tester, () async {
      expect(find.text(strings.logOutConfirmMessage), findsOneWidget);

      await tester.tap(find.text(strings.cancel));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(requests, isEmpty);
      expect(await AuthService().getToken(), 'token-123');
    });
  });

  testWidgets('keluar: beri tahu server, hapus sesi, buka layar login', (
    tester,
  ) async {
    await withDialog(tester, () async {
      await tester.tap(find.text(strings.logOut));
      await tester.pumpAndSettle();

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/logout');
      expect(requests.single.headers['Authorization'], 'Bearer token-123');
      expect(await AuthService().getToken(), isNull);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('buka'), findsNothing);
    }, isDark: true);
  });
}
