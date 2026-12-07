import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eye_lens/core/utils/form_validators.dart';

void main() {
  group('FormValidators.email', () {
    test('menolak kosong, null, dan format salah', () {
      expect(FormValidators.email(null, 'invalid'), 'invalid');
      expect(FormValidators.email('', 'invalid'), 'invalid');
      expect(FormValidators.email('   ', 'invalid'), 'invalid');
      expect(FormValidators.email('bukan-email', 'invalid'), 'invalid');
      expect(FormValidators.email('user@example', 'invalid'), 'invalid');
      expect(FormValidators.email('user@example.c', 'invalid'), 'invalid');
    });

    test('menerima email valid dan mentoleransi spasi di tepi', () {
      expect(FormValidators.email('user@example.com', 'invalid'), isNull);
      expect(FormValidators.email(' user@example.co.id ', 'invalid'), isNull);
    });
  });

  group('FormValidators.required', () {
    test('menolak kosong dan spasi saja', () {
      expect(FormValidators.required(null, 'wajib'), 'wajib');
      expect(FormValidators.required('', 'wajib'), 'wajib');
      expect(FormValidators.required('   ', 'wajib'), 'wajib');
    });

    test('menerima teks terisi', () {
      expect(FormValidators.required('Praktikan', 'wajib'), isNull);
    });
  });

  group('FormValidators.passwordComplex', () {
    test('memisahkan pesan kosong dan pesan kompleksitas', () {
      expect(
        FormValidators.passwordComplex(
          '',
          emptyMessage: 'kosong',
          complexityMessage: 'kompleks',
        ),
        'kosong',
      );
      expect(
        FormValidators.passwordComplex(
          'password123',
          emptyMessage: 'kosong',
          complexityMessage: 'kompleks',
        ),
        'kompleks',
      );
    });

    test('menerima kata sandi yang memenuhi seluruh aturan', () {
      expect(
        FormValidators.passwordComplex(
          'Rahasia123!',
          emptyMessage: 'kosong',
          complexityMessage: 'kompleks',
        ),
        isNull,
      );
    });
  });

  group('FormValidators.passwordMinLength', () {
    test('menolak kosong dan terlalu pendek', () {
      expect(
        FormValidators.passwordMinLength(
          '',
          6,
          emptyMessage: 'kosong',
          tooShortMessage: 'pendek',
        ),
        'kosong',
      );
      expect(
        FormValidators.passwordMinLength(
          '12345',
          6,
          emptyMessage: 'kosong',
          tooShortMessage: 'pendek',
        ),
        'pendek',
      );
    });

    test('menerima panjang minimum', () {
      expect(
        FormValidators.passwordMinLength(
          '123456',
          6,
          emptyMessage: 'kosong',
          tooShortMessage: 'pendek',
        ),
        isNull,
      );
    });
  });

  group('FormValidators cross-field', () {
    test('matches membandingkan dengan controller lain', () {
      final source = TextEditingController(text: 'Rahasia123!');
      addTearDown(source.dispose);

      expect(
        FormValidators.matches(
          source,
          'Rahasia123!',
          emptyMessage: 'kosong',
          mismatchMessage: 'beda',
        ),
        isNull,
      );
      expect(
        FormValidators.matches(
          source,
          'Rahasia123?',
          emptyMessage: 'kosong',
          mismatchMessage: 'beda',
        ),
        'beda',
      );
      expect(
        FormValidators.matches(
          source,
          '',
          emptyMessage: 'kosong',
          mismatchMessage: 'beda',
        ),
        'kosong',
      );
    });

    test('differentFrom menolak nilai yang sama', () {
      final source = TextEditingController(text: 'Rahasia123!');
      addTearDown(source.dispose);

      expect(
        FormValidators.differentFrom(source, 'Rahasia123!', 'sama'),
        'sama',
      );
      expect(
        FormValidators.differentFrom(source, 'RahasiaBaru123!', 'sama'),
        isNull,
      );
      // Input kosong bukan urusan validator ini; pesan kosong ditangani
      // validator kompleksitas.
      expect(FormValidators.differentFrom(source, '', 'sama'), isNull);
    });
  });
}
