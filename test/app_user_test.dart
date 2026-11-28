import 'package:flutter_test/flutter_test.dart';
import 'package:declarahorario/models/app_user.dart';

  /// Registra las pruebas de lectura del perfil y sus permisos.
void main() {
  group('Perfil de usuario y sede', () {
    test('lee el identificador y el nombre de la sede del perfil', () {
      final user = AppUser.fromMap('uid-1', {
        'email': 'profesor@example.com',
        'name': 'Profesor de prueba',
        'role': 'declarant',
        'campusId': 'pacifico',
        'campusName': 'Sede del Pacífico',
      });

      expect(user.campusId, 'pacifico');
      expect(user.campusName, 'Sede del Pacífico');
      expect(user.role, UserRole.declarant);
    });

    test('no asigna automáticamente rol declarante a un rol desconocido', () {
      expect(
        () => AppUser.fromMap('uid-2', {
          'role': 'unknown-role',
          'campusId': 'sur',
          'campusName': 'Sede del Sur',
        }),
        throwsFormatException,
      );
    });


    test('el administrador general puede existir sin sede asignada', () {
      final user = AppUser.fromMap('admin-1', {
        'email': 'admin@example.com',
        'name': 'Administrador general',
        'role': 'admin',
        'active': true,
      });

      expect(user.role, UserRole.admin);
      expect(user.campusId, isEmpty);
      expect(user.campusName, isEmpty);
    });
  });
}
