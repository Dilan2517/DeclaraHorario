part of 'app_controller.dart';

/// Acciones agrupadas por responsabilidad: admin actions.
mixin AdminActions on AppControllerBase {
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
