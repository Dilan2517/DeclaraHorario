part of 'app_controller.dart';

/// Acciones agrupadas por responsabilidad: declaration actions.
mixin DeclarationActions on AppControllerBase {
  Future<void> createDeclaration(Declaration draft) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.declarant) {
      throw Exception('Solo la persona declarante puede crear una declaración.');
    }
    if (!periodActive) {
      throw Exception('El período está cerrado. Consulte al administrador antes de crear una declaración.');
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
      period: activePeriod,
      state: 'BORRADOR',
      version: 1,
      createdAt: now,
      updatedAt: now,
      currentResponsible: 'Persona declarante',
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

  Future<void> createNewVersion(
    Declaration original,
    Declaration editedDraft,
  ) async {
    final currentUser = _requireUser();
    if (original.ownerUid != currentUser.uid) {
      throw Exception('Solo la persona declarante puede crear una nueva versión.');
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
      appointments: editedDraft.appointments,
      observations: editedDraft.observations,
      version: nextVersion,
      state: 'BORRADOR',
      updatedAt: now,
      currentResponsible: 'Persona declarante',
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

  Future<ValidationResult> validateDeclaration(Declaration declaration) async {
    final currentUser = _requireUser();
    if (declaration.ownerUid != currentUser.uid) {
      throw Exception('Solo la persona declarante puede validar este borrador.');
    }
    if (declaration.state != 'BORRADOR') {
      throw Exception('La validación se ejecuta sobre un borrador.');
    }
    final result = validationService.validate(declaration.appointments);
    if (!result.isValid) return result;
    final updated = declaration.copyWith(
      state: 'VALIDADA',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Persona declarante',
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
