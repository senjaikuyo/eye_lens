import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eye_lens/main.dart';
import 'package:eye_lens/ui/auth/auth_provider.dart';
import 'package:eye_lens/ui/auth/login_screen.dart';
import 'package:eye_lens/ui/settings/language_provider.dart';
import 'package:eye_lens/ui/settings/display_preferences_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App starts with splash screen and animates', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ],
        child: const EyeLensApp(),
      ),
    );

    // Initial frame renders splash screen
    expect(find.byType(EyeLensApp), findsOneWidget);

    // Advance timer past splash transition
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 1500));
  });

  testWidgets('Sesi yang ditolak server mengarahkan ke login', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final auth = _ExpirableAuthProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider(create: (_) => DisplayPreferencesProvider()),
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ],
        child: const EyeLensApp(),
      ),
    );

    auth.expire();
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.textContaining('Sesi Anda berakhir'), findsOneWidget);
  });
}

class _ExpirableAuthProvider extends AuthProvider {
  bool _expired = false;

  @override
  bool get sessionExpired => _expired;

  void expire() {
    _expired = true;
    notifyListeners();
  }
}
