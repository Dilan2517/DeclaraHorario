part of 'app_controller.dart';

/// Acciones agrupadas por responsabilidad: signature actions.
mixin SignatureActions on AppControllerBase {
  Future<void> requestDeclarantSignature(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    _requireState(declaration, 'VALIDADA');
    await _transition(
      declaration,
      'PENDIENTE_FIRMA_DECLARANTE',
      currentUser,
      'Declaración lista para firma',
    );
  }

  Future<void> signAsDeclarant(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    _requireState(declaration, 'PENDIENTE_FIRMA_DECLARANTE');
    final validation = validationService.validate(declaration.appointments);
    if (!validation.isValid) {
      throw Exception('La declaración ya no cumple las reglas de horario. Corrija los errores antes de firmar: ${validation.errors.join(' ')}');
    }
    final signature = _createSignature(declaration, currentUser, 'declarant');
    final updated = declaration.copyWith(
      state: 'FIRMADA_POR_DECLARANTE',
      signatures: [...declaration.signatures, signature],
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Persona declarante',
      events: [
        ...declaration.events,
        _event(
          'Firma de persona declarante registrada',
          currentUser,
          declaration.version,
          declaration.state,
          'FIRMADA_POR_DECLARANTE',
          observation: 'Firma interna ${signature.signatureId}; huella SHA-256 registrada.',
        ),
      ],
    );
    await _save(updated);
  }

  Future<void> sendToSupervisor(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    _requireState(declaration, 'FIRMADA_POR_DECLARANTE');
    await _transition(
      declaration,
      'PENDIENTE_FIRMA_SUPERIOR',
      currentUser,
      'Enviada al superior jerárquico para revisión',
      responsible: 'Superior jerárquico',
    );
  }

  Future<void> signAsSupervisor(Declaration declaration) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.supervisor) {
      throw Exception('Esta acción requiere el rol de superior jerárquico.');
    }
    if (declaration.supervisorUid != currentUser.uid) {
      throw Exception('Esta declaración no está asignada a su usuario.');
    }
    _requireState(declaration, 'PENDIENTE_FIRMA_SUPERIOR');
    final validation = validationService.validate(declaration.appointments);
    if (!validation.isValid) {
      throw Exception('La declaración tiene errores de horario y no se puede firmar: ${validation.errors.join(' ')}');
    }
    final contentHash = signatureIntegrityService.hashDeclaration(declaration);
    final declarantSignatures = declaration.signatures.where((item) => item.kind == 'declarant' && item.version == declaration.version).toList();
    final declarantSignature = declarantSignatures.isEmpty ? null : declarantSignatures.last;
    if (declarantSignature == null || declarantSignature.hash != contentHash) {
      throw Exception('La huella de la versión no coincide con la firma de la persona declarante. Se requiere una nueva versión.');
    }
    final signature = _createSignature(declaration, currentUser, 'supervisor');
    final updated = declaration.copyWith(
      state: 'FIRMADA_POR_SUPERIOR',
      signatures: [...declaration.signatures, signature],
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Administración / RR. HH.',
      events: [
        ...declaration.events,
        _event(
          'Firma del superior registrada',
          currentUser,
          declaration.version,
          declaration.state,
          'FIRMADA_POR_SUPERIOR',
          observation: 'Firma interna ${signature.signatureId}.',
        ),
      ],
    );
    await _save(updated);
  }
}
