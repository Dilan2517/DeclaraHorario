part of 'app_controller.dart';

/// Gestiona la revisión y recepción de declaraciones.
/// Permite devolver, enviar, recibir y finalizar trámites según su estado.
/// Registra los cambios realizados durante el flujo administrativo.
mixin ReviewActions on AppControllerBase {
  /// Devuelve la declaración para corrección con una observación obligatoria.
  /// Comprueba la asignación del superior y el estado del trámite.
  /// Registra la devolución y conserva el motivo en el historial.
  Future<void> returnForCorrection(
    Declaration declaration,
    String observation,
  ) async {
    final currentUser = _requireUser();
    _requireSupervisorScope(declaration, currentUser);
    _requireState(declaration, 'PENDIENTE_FIRMA_SUPERIOR');
    if (observation.trim().isEmpty) {
      throw Exception('Debe indicar el motivo de la devolución.');
    }
    final now = DateTime.now().toIso8601String();
    final updated = declaration.copyWith(
      state: 'DEVUELTA',
      returnObservation: observation.trim(),
      updatedAt: now,
      currentResponsible: 'Persona declarante',
      events: [
        ...declaration.events,
        _event(
          'Declaración devuelta para corrección',
          currentUser,
          declaration.version,
          declaration.state,
          'DEVUELTA',
          observation: observation.trim(),
        ),
      ],
    );
    await _save(updated);
  }

  /// Envía a Recursos Humanos una declaración firmada por el superior.
  /// Comprueba que el trámite esté firmado y asignado al superior actual.
  /// Cambia el estado y registra el envío a recepción administrativa.
  Future<void> sendToHr(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireSupervisorScope(declaration, currentUser);
    _requireState(declaration, 'FIRMADA_POR_SUPERIOR');
    await _transition(
      declaration,
      'ENVIADA_A_RRHH',
      currentUser,
      'Enviada a recepción administrativa',
      responsible: 'Administración / RR. HH.',
    );
  }

  /// Registra la recepción administrativa de una declaración.
  /// Comprueba el rol autorizado y que el trámite haya sido enviado.
  /// Cambia el estado y añade el evento de recepción.
  Future<void> receiveByHr(Declaration declaration) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.hr && currentUser.role != UserRole.admin) {
      throw Exception('Esta acción requiere el rol administrativo.');
    }
    _requireState(declaration, 'ENVIADA_A_RRHH');
    await _transition(
      declaration,
      'RECIBIDA_RRHH',
      currentUser,
      'Recepción administrativa registrada',
      responsible: 'Administración / RR. HH.',
    );
  }

  /// Finaliza una declaración que ya fue recibida por Recursos Humanos.
  /// Comprueba el rol autorizado y el estado previo del trámite.
  /// Registra el cierre definitivo de la declaración.
  Future<void> finalizeDeclaration(Declaration declaration) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.hr && currentUser.role != UserRole.admin) {
      throw Exception('Esta acción requiere el rol administrativo.');
    }
    _requireState(declaration, 'RECIBIDA_RRHH');
    await _transition(
      declaration,
      'FINALIZADA',
      currentUser,
      'Trámite finalizado',
      responsible: 'Trámite finalizado',
    );
  }
}
