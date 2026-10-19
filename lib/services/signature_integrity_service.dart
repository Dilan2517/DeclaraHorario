import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/declaration.dart';

/// Calcula y verifica la huella del contenido que se firma en una versión.
class SignatureIntegrityService {
  /// Genera una huella estable sin incluir el estado ni fechas de actualización.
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

  /// Comprueba que la huella guardada corresponda al contenido actual.
  bool verify(Declaration declaration, String storedHash) =>
      storedHash.isNotEmpty && hashDeclaration(declaration) == storedHash;
}
