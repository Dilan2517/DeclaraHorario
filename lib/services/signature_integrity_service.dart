import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/declaration.dart';

/// Comprueba la integridad de las declaraciones firmadas.
/// Calcula y compara huellas digitales del contenido de una versión.
/// Ayuda a detectar cambios posteriores a una firma.
class SignatureIntegrityService {
  /// Calcula la huella digital del contenido de una declaración.
  /// Normaliza los datos que forman parte de la versión firmada.
  /// Devuelve el hash utilizado para comprobar su integridad.
  String hashDeclaration(Declaration declaration) {
    final payload = <String, dynamic>{
      'id': declaration.id,
      'ownerUid': declaration.ownerUid,
      'ownerName': declaration.ownerName,
      'identification': declaration.identification,
      'phone': declaration.phone,
      'email': declaration.email,
      'unit': declaration.unit,
      'period': declaration.period,
      'version': declaration.version,
      'supervisorUid': declaration.supervisorUid,
      'campusId': declaration.campusId,
      'observations': declaration.observations,
      'appointments': declaration.appointments.map((item) => item.toMap()).toList(),
    };
    return sha256.convert(utf8.encode(jsonEncode(payload))).toString();
  }

  /// Comprueba la integridad de una firma frente a la declaración actual.
  /// Compara la huella registrada con el contenido que se quiere verificar.
  /// Devuelve si el documento coincide con la versión firmada.
  bool verify(Declaration declaration, String storedHash) =>
      storedHash.isNotEmpty && hashDeclaration(declaration) == storedHash;
}
