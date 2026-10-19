/// Roles habilitados dentro del sistema.
enum UserRole { declarant, supervisor, hr, admin }

/// Extiende los roles con su etiqueta visible en español.
extension UserRoleText on UserRole {
  /// Devuelve el nombre del rol que se muestra en pantalla.
  String get label {
    switch (this) {
      case UserRole.declarant:
        return 'Persona declarante';
      case UserRole.supervisor:
        return 'Superior jerárquico';
      case UserRole.hr:
        return 'Administración / RR. HH.';
      case UserRole.admin:
        return 'Administrador';
    }
  }
}

/// Datos básicos de la sesión autenticada.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.unit = '',
    this.identification = '',
    this.phone = '',
    this.supervisorUid = '',
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
  final String unit;
  final String identification;
  final String phone;
  final String supervisorUid;

  /// Convierte el documento de perfil de Firestore en un usuario.
  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    return AppUser(
      uid: uid,
      email: (data['email'] ?? '').toString(),
      name: (data['name'] ?? data['displayName'] ?? '').toString(),
      role: _parseRole(data['role']?.toString()),
      unit: (data['unit'] ?? '').toString(),
      identification: (data['identification'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      supervisorUid: (data['supervisorUid'] ?? '').toString(),
    );
  }

  /// Interpreta el rol almacenado en el perfil.
  static UserRole _parseRole(String? value) {
    switch (value?.toLowerCase()) {
      case 'supervisor':
        return UserRole.supervisor;
      case 'hr':
      case 'rrhh':
        return UserRole.hr;
      case 'admin':
      case 'administrator':
        return UserRole.admin;
      default:
        return UserRole.declarant;
    }
  }
}
