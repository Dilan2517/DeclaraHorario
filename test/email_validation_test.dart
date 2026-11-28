import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/core/email_validation.dart';

  /// Registra las pruebas de validación del correo de acceso.
void main() {
  group('Validación y normalización del correo de acceso', () {
    test('normaliza espacios externos y mayúsculas', () {
      expect(
        normalizeLoginEmail('  Pacifico@UCR.ac.cr  '),
        'pacifico@ucr.ac.cr',
      );
    });

    test('acepta el formato válido en minúsculas', () {
      expect(validateLoginEmail('pacifico@ucr.ac.cr'), isNull);
      expect(isLoginEmailCaseAllowed('pacifico@ucr.ac.cr'), isTrue);
    });

    test('el formato permite mayúsculas, pero la regla de acceso no', () {
      expect(validateLoginEmail('Pacifico@UCR.ac.cr'), isNull);
      expect(isLoginEmailCaseAllowed('Pacifico@UCR.ac.cr'), isFalse);
    });

    test('rechaza como forma canónica una mezcla de mayúsculas y minúsculas', () {
      expect(validateLoginEmail('pAcIfIcO@UCR.Ac.Cr'), isNull);
      expect(isLoginEmailCaseAllowed('pAcIfIcO@UCR.Ac.Cr'), isFalse);
    });

    test('la regla de acceso permite espacios externos pero no mayúsculas', () {
      expect(isLoginEmailCaseAllowed('  pacifico@ucr.ac.cr  '), isTrue);
      expect(isLoginEmailCaseAllowed('  Pacifico@ucr.ac.cr  '), isFalse);
    });

    test('muestra un mensaje genérico si el formato no es válido', () {
      expect(validateLoginEmail('pacifico-ucr'), 'Correo electrónico inválido.');
    });

    test('rechaza un correo vacío', () {
      expect(validateLoginEmail(''), 'Correo electrónico inválido.');
    });
  });
}
