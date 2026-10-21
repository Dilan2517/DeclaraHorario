/// Representa los roles disponibles en DeclaraHorario.
/// Distingue las funciones de profesor, superior, RR. HH. y administración.
/// Se utiliza para comprobar permisos y presentar las acciones permitidas.
enum UserRole { declarant, supervisor, hr, admin }

/// Agrega etiquetas legibles a los roles del sistema.
/// Convierte los valores internos de cada rol en textos para la interfaz.
/// Evita mostrar nombres técnicos a la persona usuaria.
extension UserRoleText on UserRole {
  /// Devuelve el nombre visible del rol de usuario.
  /// Selecciona la etiqueta en español correspondiente al valor interno.
  /// Permite mostrar el rol sin exponer su identificador técnico.
  String get label {
    switch (this) {
      case UserRole.declarant:
        return 'Profesor';
      case UserRole.supervisor:
        return 'Superior jerárquico';
      case UserRole.hr:
        return 'Recursos Humanos';
      case UserRole.admin:
        return 'Administrador general';
    }
  }
}

/// Representa el perfil de una persona usuaria autenticada.
/// Contiene identidad, rol, sede, unidad y superior asignado.
/// Proporciona los datos que se utilizan para aplicar permisos.
class AppUser {
  /// Crea una instancia de AppUser.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const AppUser({
    required this.uid,
    required this.email,
    required this.name,
    required this.role,
    this.unit = '',
    this.identification = '',
    this.phone = '',
    this.supervisorUid = '',
    this.campusId = '',
    this.campusName = '',
  });

  final String uid;
  final String email;
  final String name;
  final UserRole role;
  final String unit;
  final String identification;
  final String phone;
  final String supervisorUid;

  final String campusId;

  final String campusName;

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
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
      campusId: (data['campusId'] ?? '').toString().trim(),
      campusName: (data['campusName'] ?? '').toString().trim(),
    );
  }

  /// Interpreta el texto guardado para identificar el rol del usuario.
  /// Normaliza valores antiguos o equivalentes del perfil.
  /// Devuelve el rol usado para comprobar permisos.
  static UserRole _parseRole(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'declarant':
      case 'declarante':
        return UserRole.declarant;
      case 'supervisor':
        return UserRole.supervisor;
      case 'hr':
      case 'rrhh':
        return UserRole.hr;
      case 'admin':
      case 'administrator':
        return UserRole.admin;
      default:
        throw FormatException('El perfil tiene un rol desconocido: ${value ?? '(vacío)'}.');
    }
  }
}
