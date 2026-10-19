import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_user.dart';

/// Define las acciones comunes de autenticación.
abstract class AuthService {
  /// Inicia sesión y devuelve el perfil de la persona autenticada.
  Future<AppUser> signIn(String email, String password, UserRole demoRole);

  /// Cierra la sesión actual.
  Future<void> signOut();
}

/// Autenticación local para probar los flujos sin crear un proyecto Firebase.
class DemoAuthService implements AuthService {
  /// Valida las credenciales de demostración y construye el perfil de prueba.
  @override
  Future<AppUser> signIn(
    String email,
    String password,
    UserRole demoRole,
  ) async {
    if (password != 'demo123') {
      throw Exception('En modo demostración, la contraseña es demo123.');
    }

    final cleanEmail = email.trim().isEmpty ? _defaultEmail(demoRole) : email.trim();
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
      unit: 'Sede del Sur',
      identification: demoRole == UserRole.declarant ? '1-1111-1111' : '',
      phone: demoRole == UserRole.declarant ? '8888-1000' : '',
      supervisorUid: 'demo-supervisor',
    );
  }

  /// No necesita invalidar tokens porque el modo local no usa Firebase Auth.
  @override
  Future<void> signOut() async {}

  String _defaultEmail(UserRole role) => switch (role) {
        UserRole.declarant => 'declarante@ucr.ac.cr',
        UserRole.supervisor => 'superior@ucr.ac.cr',
        UserRole.hr => 'rrhh@ucr.ac.cr',
        UserRole.admin => 'admin@ucr.ac.cr',
      };
}

/// Autenticación real con Firebase Authentication y perfiles de Firestore.
class FirebaseAuthService implements AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Inicia sesión y consulta el rol en users/{uid}.
  @override
  Future<AppUser> signIn(
    String email,
    String password,
    UserRole demoRole,
  ) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        throw Exception('Firebase no devolvió un usuario autenticado.');
      }
      final profile = await _firestore.collection('users').doc(firebaseUser.uid).get();
      if (!profile.exists || profile.data() == null) {
        await _auth.signOut();
        throw Exception(
          'La cuenta inició sesión, pero no tiene perfil en users/{uid}. Solicite al administrador que lo cree.',
        );
      }
      final data = profile.data()!;
      data['email'] ??= firebaseUser.email ?? email.trim();
      data['name'] ??= firebaseUser.displayName ?? firebaseUser.email ?? '';
      return AppUser.fromMap(firebaseUser.uid, data);
    } on FirebaseAuthException catch (error) {
      throw Exception(_authMessage(error.code));
    }
  }

  /// Cierra la sesión de Firebase Authentication.
  @override
  Future<void> signOut() => _auth.signOut();

  String _authMessage(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Correo o contraseña incorrectos.';
      case 'user-disabled':
        return 'Esta cuenta está deshabilitada.';
      case 'too-many-requests':
        return 'Hubo demasiados intentos. Inténtelo más tarde.';
      case 'network-request-failed':
        return 'No se pudo conectar. Revise su conexión a Internet.';
      default:
        return 'No fue posible iniciar sesión ($code). Revise Firebase Authentication.';
    }
  }
}
