part of 'app_controller.dart';

/// Agrupa las acciones para crear y mantener declaraciones.
/// Controla borradores, nuevas versiones, validaciones y eliminaciones permitidas.
/// Verifica que cada operación corresponda a la persona propietaria.
mixin DeclarationActions on AppControllerBase {
  /// Crea una declaración asociada al profesor y al período elegido.
  /// Comprueba el rol, la configuración del período y el perfil asignado.
  /// Registra el borrador inicial con su evento de creación.
  Future<void> createDeclaration(Declaration draft) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.declarant) {
      throw Exception('Solo el profesor puede crear una declaración.');
    }
    await repository.ensureCampusActive(currentUser.campusId);
    final selectedPeriod = await repository.findPeriod(
      id: draft.periodId,
      name: draft.period.isEmpty ? activePeriod : draft.period,
    );
    if (selectedPeriod == null) {
      throw Exception('Seleccione un período académico registrado.');
    }
    if (selectedPeriod['active'] != true && selectedPeriod['acceptingDeclarations'] != true) {
      throw Exception('El período seleccionado está cerrado para nuevas declaraciones.');
    }
    if (!isDemo && currentUser.supervisorUid.trim().isEmpty) {
      throw Exception('Su perfil no tiene un superior asignado. Solicite al administrador que complete supervisorUid en users/{uid}.');
    }
    final now = DateTime.now().toIso8601String();
    final id = 'djh-${DateTime.now().microsecondsSinceEpoch}';
    final declaration = Declaration(
      id: id,
      ownerUid: currentUser.uid,
      ownerName: draft.ownerName.trim().isEmpty
          ? currentUser.name
          : draft.ownerName.trim(),
      identification: draft.identification,
      phone: draft.phone,
      email: draft.email.trim().isEmpty ? currentUser.email : draft.email,
      unit: draft.unit.trim().isEmpty ? currentUser.unit : draft.unit,
      period: (selectedPeriod['name'] ?? draft.period).toString(),
      periodId: (selectedPeriod['id'] ?? selectedPeriod['periodId'] ?? draft.periodId).toString(),
      state: 'BORRADOR',
      version: 1,
      createdAt: now,
      updatedAt: now,
      currentResponsible: 'Profesor',
      supervisorUid: currentUser.supervisorUid.isEmpty
          ? (isDemo ? 'demo-supervisor' : '')
          : currentUser.supervisorUid,
      campusId: currentUser.campusId,
      appointments: draft.appointments,
      observations: draft.observations,
      events: [
        _event(
          'Declaración creada',
          currentUser,
          1,
          '',
          'BORRADOR',
        ),
      ],
    );
    await _save(declaration);
  }

  /// Guarda los cambios permitidos en un borrador propio.
  /// Comprueba el propietario y que el trámite siga en estado borrador.
  /// Registra la modificación y actualiza la declaración.
  Future<void> updateDraft(Declaration original, Declaration editedDraft) async {
    final currentUser = _requireUser();
    _requireOwner(original, currentUser);
    _requireState(original, 'BORRADOR');
    final updated = original.copyWith(
      ownerName: editedDraft.ownerName,
      identification: editedDraft.identification,
      phone: editedDraft.phone,
      email: editedDraft.email,
      unit: editedDraft.unit,
      period: editedDraft.period,
      periodId: editedDraft.periodId,
      appointments: editedDraft.appointments,
      observations: editedDraft.observations,
      updatedAt: DateTime.now().toIso8601String(),
      events: [
        ...original.events,
        _event(
          'Borrador modificado',
          currentUser,
          original.version,
          original.state,
          original.state,
          observation: 'Se actualizaron los datos antes de firmar.',
        ),
      ],
    );
    await _save(updated);
  }

  /// Crea una versión nueva de una declaración devuelta.
  /// Comprueba que la persona sea propietaria y que el trámite esté devuelto.
  /// Conserva la versión anterior y prepara el nuevo borrador.
  Future<void> createNewVersion(
    Declaration original,
    Declaration editedDraft,
  ) async {
    final currentUser = _requireUser();
    if (original.ownerUid != currentUser.uid) {
      throw Exception('Solo el profesor puede crear una nueva versión.');
    }
    if (original.state != 'DEVUELTA') {
      throw Exception('Solo se puede crear una versión nueva después de una devolución.');
    }
    final snapshot = Map<String, dynamic>.from(original.toMap())
      ..remove('versionHistory');
    final history = [...original.versionHistory, snapshot];
    final nextVersion = original.version + 1;
    final now = DateTime.now().toIso8601String();
    final updated = original.copyWith(
      ownerName: editedDraft.ownerName,
      identification: editedDraft.identification,
      phone: editedDraft.phone,
      email: editedDraft.email,
      unit: editedDraft.unit,
      period: editedDraft.period,
      periodId: editedDraft.periodId,
      appointments: editedDraft.appointments,
      observations: editedDraft.observations,
      version: nextVersion,
      state: 'BORRADOR',
      updatedAt: now,
      currentResponsible: 'Profesor',
      returnObservation: '',
      signatures: [],
      versionHistory: history,
      events: [
        ...original.events,
        _event(
          'Nueva versión creada',
          currentUser,
          nextVersion,
          original.state,
          'BORRADOR',
          observation: 'Se conserva la versión ${original.version} en el historial.',
        ),
      ],
    );
    await _save(updated);
  }

  /// Elimina una declaración propia que aún no fue enviada al superior.
  /// Comprueba el propietario y que el estado permita eliminar el trámite.
  /// Libera las reservas temporales asociadas cuando corresponde.
  Future<void> deleteUnsubmittedDeclaration(Declaration declaration) async {
    final currentUser = _requireUser();
    _requireOwner(declaration, currentUser);
    const removableStates = <String>{
      'BORRADOR',
      'VALIDADA',
      'PENDIENTE_FIRMA_DECLARANTE',
      'FIRMADA_POR_DECLARANTE',
      'DEVUELTA',
    };
    if (!removableStates.contains(declaration.state)) {
      throw Exception('Solo puedes eliminar borradores, declaraciones no enviadas al superior o declaraciones devueltas.');
    }
    await repository.deleteUnsubmittedDeclaration(
      declaration,
      ownerUid: currentUser.uid,
    );
    await refresh();
  }

  /// Valida los horarios y comprueba si el borrador puede avanzar.
  /// Ejecuta las reglas de jornada y disponibilidad necesarias.
  /// Registra el resultado cuando la declaración supera la validación.
  Future<ValidationResult> validateDeclaration(Declaration declaration) async {
    final currentUser = _requireUser();
    if (declaration.ownerUid != currentUser.uid) {
      throw Exception('Solo el profesor puede validar este borrador.');
    }
    if (declaration.state != 'BORRADOR') {
      throw Exception('La validación se ejecuta sobre un borrador.');
    }
    final result = validationService.validate(declaration.appointments);
    if (!result.isValid) return result;

    // Comprueba también que las aulas continúen disponibles antes de cambiar
    // el estado del borrador. La reserva se vuelve a comprobar al guardar.
    await repository.validateClassroomAvailability(
      appointments: declaration.appointments,
      campusId: declaration.campusId,
      ownerUid: declaration.ownerUid,
      declarationId: declaration.id,
      periodId: declaration.periodId,
      periodName: declaration.period,
    );

    final updated = declaration.copyWith(
      state: 'VALIDADA',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Profesor',
      events: [
        ...declaration.events,
        _event(
          'Validación ejecutada',
          currentUser,
          declaration.version,
          declaration.state,
          'VALIDADA',
          observation: 'Horas semanales declaradas: ${result.totalWeeklyHours.toStringAsFixed(1)}.',
        ),
      ],
    );
    await _save(updated);
    return result;
  }
}
