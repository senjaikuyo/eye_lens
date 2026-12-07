import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/core/services/display_preferences_provider.dart';
import 'package:eye_lens/core/utils/form_validators.dart';
import 'package:eye_lens/core/widgets/custom_auth_field.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const strings = AppStrings(isIndonesian: true);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<GlobalKey<FormState>> pumpField(
    WidgetTester tester, {
    required TextEditingController controller,
  }) async {
    final formKey = GlobalKey<FormState>();

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => DisplayPreferencesProvider(),
        child: MaterialApp(
          home: Scaffold(
            body: Form(
              key: formKey,
              child: CustomAuthField(
                label: strings.email,
                controller: controller,
                validator: (value) =>
                    FormValidators.email(value, strings.emailInvalid),
              ),
            ),
          ),
        ),
      ),
    );

    return formKey;
  }

  testWidgets('error langsung muncul saat email tidak valid diketik', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await pumpField(tester, controller: controller);
    expect(find.text(strings.emailInvalid), findsNothing);

    await tester.enterText(find.byType(TextField), 'bukan-email');
    await tester.pump();

    expect(find.text(strings.emailInvalid), findsOneWidget);
  });

  testWidgets('error hilang setelah email diperbaiki tanpa menekan tombol', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await pumpField(tester, controller: controller);

    await tester.enterText(find.byType(TextField), 'bukan-email');
    await tester.pump();
    expect(find.text(strings.emailInvalid), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'user@example.com');
    await tester.pump();

    expect(find.text(strings.emailInvalid), findsNothing);
  });

  testWidgets('validate() dari GlobalKey<FormState> menolak isian kosong', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    final formKey = await pumpField(tester, controller: controller);

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text(strings.emailInvalid), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'user@example.com');
    await tester.pump();

    expect(formKey.currentState!.validate(), isTrue);
    expect(find.text(strings.emailInvalid), findsNothing);
  });
}
