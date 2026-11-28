part of 'app_controller.dart';

/// Gestiona las firmas del profesor y del superior asignado.
/// Comprueba permisos, estado e integridad antes de firmar o enviar.
/// Conserva la trazabilidad de las decisiones de firma.
mixin SignatureActions on AppControllerBase {
  /// Prepara una declaración validada para la firma del profesor.
  /// Comprueba que el usuario sea propietario y que el estado sea válido.
  /// Cambia el trámite al estado pendiente de firma del declarante.
  Future<void> requestDeclarantSignature(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    await repository.ensureCampusActive(currentUser.campusId);
    _requireState(declaration, 'VALIDADA');
    await _transition(
      declaration,
      'PENDIENTE_FIRMA_DECLARANTE',
      currentUser,
      'Declaración lista para firma',
    );
  }

  /// Registra la firma bajo juramento del profesor.
  /// Revalida el contenido y comprueba la integridad de la versión.
  /// Guarda la firma asociada al contenido que el profesor confirma.
  Future<void> signAsDeclarant(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    await repository.ensureCampusActive(currentUser.campusId);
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

  /// Envía al superior asignado una declaración firmada por el profesor.
  /// Comprueba la propiedad y el estado de la firma del declarante.
  /// Registra el envío para revisión jerárquica.
  Future<void> sendToSupervisor(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    await repository.ensureCampusActive(currentUser.campusId);
    _requireState(declaration, 'FIRMADA_POR_DECLARANTE');
    await _transition(
      declaration,
      'PENDIENTE_FIRMA_SUPERIOR',
      currentUser,
      'Enviada al superior jerárquico para revisión',
      responsible: 'Superior jerárquico',
    );
  }

  /// Registra la firma del superior responsable.
  /// Comprueba asignación, estado e integridad del documento.
  /// Avanza el trámite a la siguiente etapa del flujo.
  Future<void> signAsSupervisor(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireSupervisorScope(declaration, currentUser);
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
    final now = DateTime.now().toIso8601String();
    final signedAndSentEvent = _event(
      'Declaración aprobada, firmada y enviada automáticamente a RR. HH.',
      currentUser,
      declaration.version,
      declaration.state,
      'ENVIADA_A_RRHH',
      observation: 'Firma interna ${signature.signatureId}. La revisión jerárquica quedó completada y el expediente pasó a recepción administrativa.',
    );
    final updated = declaration.copyWith(
      // La aprobación del superior completa su etapa y entrega el expediente a RR. HH.
      // La firma se conserva en signatures y el expediente avanza a recepción de RR. HH.
      state: 'ENVIADA_A_RRHH',
      signatures: [...declaration.signatures, signature],
      updatedAt: now,
      currentResponsible: 'Recursos Humanos',
      events: [...declaration.events, signedAndSentEvent],
    );
    await _save(updated);
  }
}
