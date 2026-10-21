part of 'app_controller.dart';

/// Agrupa las operaciones reservadas a la administración.
/// Gestiona períodos, anulaciones y registros relacionados con documentos.
/// Mantiene las reglas de acceso antes de actualizar el estado del sistema.
mixin AdminActions on AppControllerBase {
  /// Actualiza el nombre y la disponibilidad del período activo.
  /// Comprueba que la operación se ejecute con el rol administrador.
  /// Guarda la configuración y notifica el cambio a la interfaz.
  Future<void> updateActivePeriod(String name, bool enabled) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.admin) {
      throw Exception('Solo un administrador puede cambiar el período activo.');
    }
    if (name.trim().isEmpty) throw Exception('Digite el nombre del período.');
    await repository.saveActivePeriod(name.trim(), enabled);
    activePeriod = name.trim();
    periodActive = enabled;
    notifyListeners();
  }

  /// Crea o modifica un período académico y sus fechas.
  /// Valida el acceso administrativo antes de guardar el período.
  /// Actualiza el período predeterminado y el estado de disponibilidad.
  Future<void> updatePeriod({
    String id = '',
    required String name,
    required String startDate,
    required String endDate,
    required bool acceptingDeclarations,
  }) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.admin) {
      throw Exception('Solo un administrador puede gestionar los períodos académicos.');
    }
    await repository.savePeriod(
      id: id,
      name: name,
      startDate: startDate,
      endDate: endDate,
      acceptingDeclarations: acceptingDeclarations,
      makeDefault: acceptingDeclarations,
    );
    final defaultPeriod = await repository.getActivePeriod();
    final availablePeriods = await repository.listPeriods(acceptingOnly: true);
    activePeriod = (defaultPeriod['name'] ?? name).toString();
    periodActive = availablePeriods.isNotEmpty;
    notifyListeners();
  }

  /// Anula una declaración que aún puede cancelarse.
  /// Exige permisos administrativos y un motivo no vacío.
  /// Registra la anulación en el historial del trámite.
  Future<void> cancelDeclaration(Declaration declaration, String reason) async {
    final currentUser = _requireUser();
    if (currentUser.role != UserRole.admin) {
      throw Exception('Solo un administrador puede anular una declaración.');
    }
    if (declaration.state == 'FINALIZADA' || declaration.state == 'ANULADA') {
      throw Exception('El trámite ya se encuentra en un estado terminal.');
    }
    if (reason.trim().isEmpty) {
      throw Exception('Debe indicar el motivo de la anulación.');
    }
    final updated = declaration.copyWith(
      state: 'ANULADA',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Trámite anulado',
      events: [
        ...declaration.events,
        _event(
          'Declaración anulada',
          currentUser,
          declaration.version,
          declaration.state,
          'ANULADA',
          observation: reason.trim(),
        ),
      ],
    );
    await _save(updated);
  }

  /// Registra la dirección del PDF final guardado en la nube.
  /// Omite el registro cuando no se recibe una URL válida.
  /// Añade el evento de almacenamiento al historial de la declaración.
  Future<void> recordPdfUpload(Declaration declaration, String? url) async {
    if (url == null || url.isEmpty) return;
    final currentUser = _requireUser();
    final updated = declaration.copyWith(
      updatedAt: DateTime.now().toIso8601String(),
      events: [
        ...declaration.events,
        _event(
          'PDF final guardado en Cloud Storage',
          currentUser,
          declaration.version,
          declaration.state,
          declaration.state,
          observation: url,
        ),
      ],
    );
    await _save(updated);
  }
}
