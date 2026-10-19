part of 'app_controller.dart';

/// Acciones agrupadas por responsabilidad: review actions.
mixin ReviewActions on AppControllerBase {
  Future<void> returnForCorrection(
    Declaration declaration,
    String observation,
  ) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.supervisor) {
      throw Exception('Esta acción requiere el rol de superior jerárquico.');
    }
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

  Future<void> sendToHr(Declaration declaration) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.supervisor) {
      throw Exception('Solo el superior jerárquico puede remitir a RR. HH.');
    }
    _requireState(declaration, 'FIRMADA_POR_SUPERIOR');
    await _transition(
      declaration,
      'ENVIADA_A_RRHH',
      currentUser,
      'Enviada a recepción administrativa',
      responsible: 'Administración / RR. HH.',
    );
  }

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
