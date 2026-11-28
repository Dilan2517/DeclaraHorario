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

  /// Crea una declaración a partir de la distribución académica del superior.
  /// Guarda cursos, aulas y bloques semanales en el mismo expediente.
  /// El profesor recibe ese expediente para aceptarlo antes de completarlo y firmarlo.
  Future<void> createAssignedDeclaration({
    required Map<String, dynamic> teacherProfile,
    required String periodId,
    required List<Map<String, dynamic>> schedules,
  }) async {
    final actor = _requireUser();
    if (actor.role != UserRole.supervisor) throw Exception('Solo el superior jerárquico puede crear declaraciones asignadas.');
    if (actor.campusId.trim().isEmpty || actor.unit.trim().isEmpty) throw Exception('El perfil del superior debe tener sede y unidad configuradas.');
    if (schedules.isEmpty) throw Exception('Agregue al menos un curso al horario.');
    await repository.ensureCampusActive(actor.campusId);

    final teacherUid = (teacherProfile['uid'] ?? '').toString();
    final teachers = await repository.listUserProfiles(campusId: actor.campusId);
    final matches = teachers.where((item) =>
      item['uid'] == teacherUid &&
      ['declarant', 'declarante'].contains((item['role'] ?? '').toString()) &&
      item['active'] == true &&
      item['campusId'] == actor.campusId &&
      item['supervisorUid'] == actor.uid &&
      (item['unit'] ?? '').toString().trim() == actor.unit.trim()
    ).toList();
    if (matches.isEmpty) throw Exception('El profesor no está activo o no pertenece a su sede, unidad y supervisión.');
    final teacher = matches.first;
    // Se permiten varias declaraciones para el mismo ciclo.
    // La disponibilidad se determina por coincidencia de día y traslape horario.
    final period = await repository.findPeriod(id: periodId);
    if (period == null || period['active'] != true) throw Exception('Seleccione un ciclo académico activo.');
    final startDate = (period['startDate'] ?? '').toString();
    final endDate = (period['endDate'] ?? '').toString();
    if (startDate.isEmpty || endDate.isEmpty) throw Exception('El ciclo debe tener fechas de inicio y finalización configuradas.');

    final courses = await repository.listCourses(campusId: actor.campusId);
    final rooms = await repository.listClassrooms(campusId: actor.campusId, activeOnly: true);
    final appointments = <Appointment>[];
    final dailyMinutes = <String, int>{};
    for (final row in schedules) {
      final courseId = (row['courseId'] ?? '').toString();
      final classroomId = (row['classroomId'] ?? '').toString();
      final days = (row['days'] as List? ?? const []).map((item) => item.toString()).toSet();
      final startTime = (row['startTime'] ?? '').toString();
      final endTime = (row['endTime'] ?? '').toString();
      final start = _assignmentMinutes(startTime);
      final end = _assignmentMinutes(endTime);
      if (days.isEmpty) throw Exception('Seleccione al menos un día para cada curso.');
      if (start < 7 * 60 || end > 20 * 60 || end <= start || (start < 13 * 60 && end > 12 * 60)) {
        throw Exception('Los horarios deben estar entre 07:00 y 20:00 y no pueden incluir el descanso de 12:00 a 13:00.');
      }
      final courseMatches = courses.where((item) => item['id'] == courseId).toList();
      final roomMatches = rooms.where((item) => item['id'] == classroomId).toList();
      if (courseMatches.isEmpty || roomMatches.isEmpty) throw Exception('Uno de los cursos o aulas ya no está disponible en esta sede.');
      final course = courseMatches.first;
      final room = roomMatches.first;
      for (final day in days) {
        dailyMinutes[day] = (dailyMinutes[day] ?? 0) + end - start;
        if (dailyMinutes[day]! > 600) throw Exception('El profesor no puede superar 10 horas asignadas en un mismo día.');
      }
      appointments.add(Appointment(
        workplace: (room['name'] ?? '').toString(),
        position: '${course['code'] ?? ''} · ${course['name'] ?? ''}',
        expectedWeeklyHours: ((end - start) * days.length) / 60,
        validFrom: startDate,
        validTo: endDate,
        classroomId: classroomId,
        courseId: courseId,
        courseCode: (course['code'] ?? '').toString(),
        courseName: (course['name'] ?? '').toString(),
        group: (row['group'] ?? '').toString(),
        blocks: days.map((day) => ScheduleBlock(day: day, startTime: startTime, endTime: endTime, institution: actor.campusName)).toList(),
      ));
    }
    final validation = validationService.validate(appointments);
    if (!validation.isValid) throw Exception(validation.errors.join('\n'));

    final activeDeclarations = declarations.where((item) =>
      item.periodId == periodId &&
      !['RECHAZADA_POR_DECLARANTE', 'ANULADA', 'CICLO_CERRADO'].contains(item.state)
    ).toList();

    // El máximo diario de diez horas se aplica sumando las declaraciones activas
    // que el profesor ya tiene en este ciclo, no solo la declaración nueva.
    for (final existing in activeDeclarations.where((item) => item.ownerUid == teacherUid)) {
      for (final appointment in existing.appointments) {
        for (final block in appointment.blocks) {
          final start = _assignmentMinutes(block.startTime);
          final end = _assignmentMinutes(block.endTime);
          if (end > start) {
            dailyMinutes[block.day] = (dailyMinutes[block.day] ?? 0) + end - start;
            if (dailyMinutes[block.day]! > 600) {
              throw Exception('El profesor superaría las 10 horas asignadas el ${block.day} al agregar esta declaración.');
            }
          }
        }
      }
    }
    for (final existing in activeDeclarations) {
      for (final existingAppointment in existing.appointments) {
        for (final existingBlock in existingAppointment.blocks) {
          for (final proposedAppointment in appointments) {
            for (final proposedBlock in proposedAppointment.blocks) {
              if (existingBlock.day != proposedBlock.day) continue;
              final existingStart = _assignmentMinutes(existingBlock.startTime);
              final existingEnd = _assignmentMinutes(existingBlock.endTime);
              final proposedStart = _assignmentMinutes(proposedBlock.startTime);
              final proposedEnd = _assignmentMinutes(proposedBlock.endTime);
              if (proposedStart >= existingEnd || existingStart >= proposedEnd) continue;
              if (existing.ownerUid == teacherUid) {
                throw Exception('El profesor ya tiene una declaración con un horario que se traslapa el ${proposedBlock.day}.');
              }
              if (existingAppointment.classroomId == proposedAppointment.classroomId) {
                throw Exception('El aula ${proposedAppointment.workplace} ya está asignada en ese horario el ${proposedBlock.day}.');
              }
            }
          }
        }
      }
    }

    final now = DateTime.now().toIso8601String();
    final id = 'djh-${DateTime.now().microsecondsSinceEpoch}';
    await repository.validateClassroomAvailability(
      appointments: appointments,
      campusId: actor.campusId,
      ownerUid: teacherUid,
      declarationId: id,
      periodId: periodId,
      periodName: (period['name'] ?? '').toString(),
      supervisorUid: actor.uid,
    );
    final declaration = Declaration(
      id: id,
      ownerUid: teacherUid,
      ownerName: (teacher['name'] ?? '').toString(),
      identification: '',
      phone: '',
      email: (teacher['email'] ?? '').toString(),
      unit: (teacher['unit'] ?? actor.unit).toString(),
      period: (period['name'] ?? '').toString(),
      periodId: periodId,
      state: 'PENDIENTE_ACEPTACION',
      version: 1,
      createdAt: now,
      updatedAt: now,
      currentResponsible: 'Profesor',
      supervisorUid: actor.uid,
      campusId: actor.campusId,
      appointments: appointments,
      observations: '',
      events: [_event('Declaración asignada por el superior', actor, 1, '', 'PENDIENTE_ACEPTACION')],
    );
    await _save(declaration);
  }

  /// Acepta la declaración que el superior asignó al profesor.
  /// Completa los datos personales desde el perfil autenticado y pasa a borrador.
  /// Conserva el mismo expediente para continuar con validación y firmas.
  Future<void> acceptAssignedDeclaration(Declaration declaration) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.declarant || declaration.ownerUid != currentUser.uid) throw Exception('Esta declaración no pertenece al profesor autenticado.');
    _requireState(declaration, 'PENDIENTE_ACEPTACION');
    final updated = declaration.copyWith(
      ownerName: currentUser.name,
      identification: currentUser.identification,
      phone: currentUser.phone,
      email: currentUser.email,
      unit: currentUser.unit,
      state: 'BORRADOR',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Profesor',
      events: [...declaration.events, _event('Asignación aceptada por el profesor', currentUser, declaration.version, declaration.state, 'BORRADOR')],
    );
    await _save(updated);
  }

  /// Rechaza una declaración asignada y conserva el motivo en su historial.
  /// Solo permite la decisión al profesor propietario mientras está pendiente.
  /// El expediente permanece visible para el superior como antecedente.
  Future<void> rejectAssignedDeclaration(Declaration declaration, String reason) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.declarant || declaration.ownerUid != currentUser.uid) throw Exception('Esta declaración no pertenece al profesor autenticado.');
    if (reason.trim().isEmpty) throw Exception('Indique el motivo del rechazo.');
    _requireState(declaration, 'PENDIENTE_ACEPTACION');
    final updated = declaration.copyWith(
      state: 'RECHAZADA_POR_DECLARANTE',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Superior',
      returnObservation: reason.trim(),
      events: [...declaration.events, _event('Declaración asignada rechazada', currentUser, declaration.version, declaration.state, 'RECHAZADA_POR_DECLARANTE', observation: reason.trim())],
    );
    await _save(updated);
  }

  /// Genera una declaración con las asignaciones aceptadas de un ciclo.
  /// Exige que el profesor haya respondido todas las asignaciones de ese período.
  /// Después crea el borrador que continúa por las firmas y revisión habituales.
  Future<void> createDeclarationFromAcceptedAssignments(String periodId) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.declarant) throw Exception('Solo el profesor puede continuar con su declaración.');
    final assignments = await repository.listTeachingAssignments(currentUser);
    final periodAssignments = assignments.where((item) => item['periodId'] == periodId && !['CANCELLED'].contains(item['status'])).toList();
    if (periodAssignments.isEmpty) throw Exception('No hay asignaciones para ese ciclo.');
    if (periodAssignments.any((item) => item['status'] == 'PENDING_ACCEPTANCE')) throw Exception('Debe responder todas las asignaciones pendientes antes de generar la declaración.');
    final accepted = periodAssignments.where((item) => item['status'] == 'ACCEPTED').toList();
    if (accepted.isEmpty) throw Exception('No hay asignaciones aceptadas para generar la declaración.');
    // Puede haber varias declaraciones en el mismo ciclo si sus bloques no se traslapan.
    final periods = await repository.listPeriods();
    final matching = periods.where((item) => (item['id'] ?? item['periodId'] ?? '').toString() == periodId).toList();
    if (matching.isEmpty) throw Exception('No se encontró el ciclo académico de las asignaciones.');
    final period = matching.first;
    final startDate = (period['startDate'] ?? '').toString();
    final endDate = (period['endDate'] ?? '').toString();
    if (startDate.isEmpty || endDate.isEmpty) throw Exception('El ciclo debe tener fechas de inicio y finalización configuradas.');
    final appointments = accepted.map((item) {
      final start = _assignmentMinutes((item['startTime'] ?? '').toString());
      final end = _assignmentMinutes((item['endTime'] ?? '').toString());
      final storedDays = item['days'];
      final days = storedDays is List && storedDays.isNotEmpty
          ? storedDays.map((value) => value.toString()).toList()
          : <String>[(item['day'] ?? '').toString()];
      final scheduleBlocks = days.map((day) => ScheduleBlock(
        day: day,
        startTime: (item['startTime'] ?? '').toString(),
        endTime: (item['endTime'] ?? '').toString(),
        institution: currentUser.campusName,
      )).toList();
      return Appointment(
        workplace: (item['classroomName'] ?? '').toString(),
        position: '${item['courseCode'] ?? ''} · ${item['courseName'] ?? ''}',
        expectedWeeklyHours: ((end - start) / 60) * scheduleBlocks.length,
        validFrom: startDate,
        validTo: endDate,
        classroomId: (item['classroomId'] ?? '').toString(),
        blocks: scheduleBlocks,
      );
    }).toList();
    final validation = validationService.validate(appointments);
    if (!validation.isValid) throw Exception(validation.errors.join('\n'));
    final draft = Declaration(
      id: '', ownerUid: currentUser.uid, ownerName: currentUser.name,
      identification: currentUser.identification, phone: currentUser.phone,
      email: currentUser.email, unit: currentUser.unit,
      period: (period['name'] ?? '').toString(), periodId: periodId,
      state: 'BORRADOR', version: 1, createdAt: '', updatedAt: '',
      currentResponsible: 'Profesor', supervisorUid: currentUser.supervisorUid,
      campusId: currentUser.campusId, appointments: appointments,
      observations: 'Declaración generada a partir de asignaciones académicas aceptadas.',
    );
    await createDeclaration(draft);
  }

  int _assignmentMinutes(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  /// Guarda los cambios permitidos en un borrador propio.
  /// Comprueba el propietario y que el trámite siga en estado borrador.
  /// Registra la modificación y actualiza la declaración.
  Future<void> updateDraft(Declaration original, Declaration editedDraft) async {
    final currentUser = _requireUser();
    _requireOwner(original, currentUser);
    _requireState(original, 'BORRADOR');
    if (original.isSupervisorAssigned) {
      throw Exception('El profesor no puede editar una declaración ni modificar los cursos, aulas u horarios asignados por el superior.');
    }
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
    if (original.isSupervisorAssigned) {
      throw Exception('Esta declaración contiene horarios asignados por el superior. Solicite al superior que corrija y vuelva a emitir la asignación.');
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
    if (currentUser.role == UserRole.declarant || declaration.isSupervisorAssigned) {
      throw Exception('El profesor no puede eliminar una declaración ni el horario asignado por su superior.');
    }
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
      supervisorUid: declaration.supervisorUid,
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
