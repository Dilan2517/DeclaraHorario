import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/email_validation.dart';
import '../models/app_user.dart';

/// Define las operaciones comunes de autenticación.
/// Permite iniciar y cerrar sesiones sin depender de una implementación concreta.
/// Facilita utilizar autenticación real o de demostración.
abstract class AuthService {
  /// Inicia una sesión con las credenciales o el rol de prueba recibido.
  /// Comprueba los datos de acceso mediante el servicio correspondiente.
  /// Devuelve el usuario autenticado o informa el motivo del rechazo.
  Future<AppUser> signIn(String email, String password, UserRole demoRole);

  /// Cierra la sesión de la persona usuaria actual.
  /// Ejecuta la operación en el servicio de autenticación configurado.
  /// Permite limpiar el estado de acceso en la aplicación.
  Future<void> signOut();
}

/// Implementa el inicio de sesión en modo demostración.
/// Proporciona perfiles de prueba sin conectarse a Firebase Authentication.
/// Permite probar la interfaz con roles simulados.
class DemoAuthService implements AuthService {
  /// Inicia una sesión con las credenciales o el rol de prueba recibido.
  /// Comprueba los datos de acceso mediante el servicio correspondiente.
  /// Devuelve el usuario autenticado o informa el motivo del rechazo.
  @override
  Future<AppUser> signIn(
    String email,
    String password,
    UserRole demoRole,
  ) async {
    if (password != 'demo123') {
      throw Exception('En modo demostración, la contraseña es demo123.');
    }

    final cleanEmail = email.trim().isEmpty
        ? _defaultEmail(demoRole)
        : normalizeLoginEmail(email);
    final name = switch (demoRole) {
      UserRole.declarant => 'María Fernanda Solís',
      UserRole.supervisor => 'Carlos Andrés Jiménez',
      UserRole.hr => 'Unidad de Recursos Humanos',
      UserRole.admin => 'Administración del sistema',
    };
    final uid = switch (demoRole) {
      UserRole.declarant => 'demo-declarant',
      UserRole.supervisor => 'demo-supervisor',
      UserRole.hr => 'demo-hr',
      UserRole.admin => 'demo-admin',
    };

    return AppUser(
      uid: uid,
      email: cleanEmail,
      name: name,
      role: demoRole,
      unit: demoRole == UserRole.admin ? 'Administración general' : 'Sede del Sur',
      identification: demoRole == UserRole.declarant ? '1-1111-1111' : '',
      phone: demoRole == UserRole.declarant ? '8888-1000' : '',
      supervisorUid: 'demo-supervisor',
      campusId: demoRole == UserRole.admin ? '' : 'sur',
      campusName: demoRole == UserRole.admin ? '' : 'Sede del Sur',
    );
  }

  /// Cierra la sesión de la persona usuaria actual.
  /// Ejecuta la operación en el servicio de autenticación configurado.
  /// Permite limpiar el estado de acceso en la aplicación.
  @override
  Future<void> signOut() async {}

  /// Obtiene el correo predeterminado para el servicio de demostración.
  /// Usa el rol o los datos disponibles para seleccionar una cuenta de prueba.
  /// Devuelve el correo que utiliza el inicio de sesión local.
  String _defaultEmail(UserRole role) => switch (role) {
        UserRole.declarant => 'declarante@ucr.ac.cr',
        UserRole.supervisor => 'superior@ucr.ac.cr',
        UserRole.hr => 'rrhh@ucr.ac.cr',
        UserRole.admin => 'admin@ucr.ac.cr',
      };
}

/// Implementa la autenticación mediante Firebase.
/// Valida las credenciales y consulta el perfil asociado a la cuenta.
/// Devuelve la información necesaria para iniciar o cerrar la sesión.
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Inicia una sesión con las credenciales o el rol de prueba recibido.
  /// Comprueba los datos de acceso mediante el servicio correspondiente.
  /// Devuelve el usuario autenticado o informa el motivo del rechazo.
  @override
  Future<AppUser> signIn(
    String email,
    String password,
    UserRole demoRole,
  ) async {
    // Rechaza variantes con mayúsculas usando el mismo mensaje genérico
    // que se utiliza cuando las credenciales no son correctas.
    final rawEmail = email.trim();
    if (!isLoginEmailCaseAllowed(rawEmail)) {
      throw Exception('Correo o contraseña incorrectos.');
    }
    final enteredEmail = normalizeLoginEmail(rawEmail);

    late final UserCredential credential;
    try {
      credential = await _auth.signInWithEmailAndPassword(
        email: enteredEmail,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw Exception(_authMessage(error.code));
    }

    final firebaseUser = credential.user;
    if (firebaseUser == null) {
      await _auth.signOut();
      throw Exception('Firebase no devolvió un usuario autenticado.');
    }

    try {
      final profile = await _firestore.collection('users').doc(firebaseUser.uid).get();
      if (!profile.exists || profile.data() == null) {
        throw Exception(
          'La cuenta inició sesión, pero no tiene perfil en users/{uid}. '
          'El administrador debe crear el perfil y asignarle un rol válido.',
        );
      }

      final data = profile.data()!;
      if (data['active'] != true) {
        throw Exception('Esta cuenta está deshabilitada. Contacte al administrador.');
      }

      final authEmail = normalizeLoginEmail(firebaseUser.email ?? '');
      if (enteredEmail != authEmail) {
        await _auth.signOut();
        throw Exception('Correo o contraseña incorrectos.');
      }

      // Después de que la persona confirma el nuevo correo en Firebase,
      // sincronizamos el perfil de Firestore sin permitir cambios en rol o sede.
      final registeredEmail = normalizeLoginEmail(
        (data['email'] ?? '').toString(),
      );
      if (registeredEmail != authEmail && firebaseUser.emailVerified) {
        try {
          await profile.reference.update({
            'email': firebaseUser.email,
            'updatedAt': DateTime.now().toIso8601String(),
          });
          data['email'] = firebaseUser.email;
        } on FirebaseException {
          await _auth.signOut();
          throw Exception(
            'Se verificó un cambio de correo, pero no se pudo actualizar el perfil. '
            'Revise las reglas de Firestore y vuelva a iniciar sesión.',
          );
        }
      } else if (registeredEmail != authEmail) {
        await _auth.signOut();
        throw Exception('Correo o contraseña incorrectos.');
      }

      final role = (data['role'] ?? '').toString().trim().toLowerCase();
      const validRoles = {
        'declarant', 'declarante', 'supervisor', 'hr', 'rrhh', 'admin', 'administrator',
      };
      if (!validRoles.contains(role)) {
        throw Exception('El perfil no tiene un rol válido. Contacte al administrador.');
      }

      final campusId = (data['campusId'] ?? '').toString().trim();
      final campusName = (data['campusName'] ?? '').toString().trim();
      // El administrador general trabaja en todas las sedes y no tiene una asignada.
      // Los demás roles deben tener campusId y campusName en su perfil.
      if (role != 'admin' && role != 'administrator' &&
          (campusId.isEmpty || campusName.isEmpty)) {
        throw Exception(
          'El perfil no tiene una sede asignada. El administrador debe completar '
          'campusId y campusName en users/{uid}.',
        );
      }

      data['email'] ??= firebaseUser.email ?? enteredEmail;
      data['name'] ??= firebaseUser.displayName ?? firebaseUser.email ?? '';
      return AppUser.fromMap(firebaseUser.uid, data);
    } catch (_) {
      // Si falta el perfil o sus datos son inválidos, no dejamos una sesión parcial.
      await _auth.signOut();
      rethrow;
    }
  }

  /// Cierra la sesión de la persona usuaria actual.
  /// Ejecuta la operación en el servicio de autenticación configurado.
  /// Permite limpiar el estado de acceso en la aplicación.
  @override
  Future<void> signOut() => _auth.signOut();

  /// Prepara un mensaje de error de autenticación comprensible.
  /// Interpreta el error recibido del servicio de acceso.
  /// Devuelve el texto que puede mostrar la interfaz.
  String _authMessage(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Correo o contraseña incorrectos.';
      case 'invalid-email':
        return 'Correo electrónico inválido.';
      case 'user-disabled':
        return 'Esta cuenta está deshabilitada.';
      case 'too-many-requests':
        return 'Hubo demasiados intentos. Inténtelo más tarde.';
      case 'network-request-failed':
        return 'No se pudo conectar. Revise su conexión a Internet.';
      default:
        return 'No fue posible iniciar sesión. Inténtelo nuevamente o contacte al administrador.';
    }
  }
}
