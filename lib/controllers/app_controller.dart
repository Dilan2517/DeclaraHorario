import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_config.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/auth_service.dart';
import '../services/declaration_repository.dart';
import '../services/validation_service.dart';
import '../services/signature_integrity_service.dart';

part 'declaration_actions.dart';
part 'signature_actions.dart';
part 'review_actions.dart';
part 'admin_actions.dart';

/// Controla la sesión, las declaraciones y las transiciones del trámite.
abstract class AppControllerBase extends ChangeNotifier {
  AppControllerBase({required this.authService, required this.repository});

  final AuthService authService;
  final DeclarationRepository repository;
  final ValidationService validationService = ValidationService();
  final SignatureIntegrityService signatureIntegrityService = SignatureIntegrityService();

  AppUser? user;
  List<Declaration> declarations = [];
  bool busy = false;
  String? errorMessage;
  String activePeriod = AppConfig.demoPeriod;
  bool periodActive = !AppConfig.useFirebase;
  StreamSubscription<List<Declaration>>? _declarationSubscription;

  bool get isDemo => !AppConfig.useFirebase;

  @override
  void dispose() {
    _declarationSubscription?.cancel();
    super.dispose();
  }

  /// Inicia sesión y carga los trámites que la persona puede consultar.
  Future<void> signIn(
    String email,
    String password,
    UserRole demoRole,
  ) async {
    busy = true;
    errorMessage = null;
    notifyListeners();
    try {
      user = await authService.signIn(email, password, demoRole);
      final period = await repository.getActivePeriod();
      activePeriod = (period['name'] ?? AppConfig.demoPeriod).toString();
      periodActive = period['active'] == true;
      await refresh();
      await _declarationSubscription?.cancel();
      _declarationSubscription = repository.watchFor(user!).listen(
        (items) { declarations = items; notifyListeners(); },
        onError: (Object error) { errorMessage = _cleanError(error); notifyListeners(); },
      );
    } catch (error) {
      user = null;
      errorMessage = _cleanError(error);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Cierra la sesión actual y limpia los datos de pantalla.
  Future<void> signOut() async {
    await _declarationSubscription?.cancel();
    _declarationSubscription = null;
    await authService.signOut();
    user = null;
    declarations = [];
    errorMessage = null;
    notifyListeners();
  }

  /// Actualiza la lista de declaraciones del usuario autenticado.
  Future<void> refresh() async {
    final currentUser = user;
    if (currentUser == null) return;
    declarations = await repository.listFor(currentUser);
    notifyListeners();
  }

  /// Cambia el período activo; la acción se limita al rol administrador.
  /// Crea un borrador inicial asociado al usuario autenticado.
  /// Actualiza el contenido de un borrador que todavía no ha sido firmado.
  /// Crea una versión nueva conservando como historial la versión devuelta.
  /// Ejecuta las reglas de horario y marca la declaración como validada si no hay errores.
  /// Prepara una declaración validada para la firma de la persona declarante.
  /// Registra la confirmación explícita de la persona declarante.
  /// Remite al superior una versión ya firmada por la persona declarante.
  /// Aprueba y registra la firma interna del superior jerárquico.
  /// Devuelve la declaración al usuario con una observación obligatoria.
  /// Envía la declaración firmada por ambas partes a la bandeja administrativa.
  /// Marca como recibida una declaración enviada a Recursos Humanos.
  /// Finaliza el trámite que ya fue recibido por Recursos Humanos.
  /// Anula un trámite desde la administración, dejando registro en auditoría.
  /// Guarda la URL del PDF final en la auditoría de la declaración.
  Future<void> _transition(
    Declaration declaration,
    String newState,
    AppUser currentUser,
    String eventName, {
    String? responsible,
  }) async {
    final updated = declaration.copyWith(
      state: newState,
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: responsible ?? _responsibleFor(newState),
      events: [
        ...declaration.events,
        _event(
          eventName,
          currentUser,
          declaration.version,
          declaration.state,
          newState,
        ),
      ],
    );
    await _save(updated);
  }

  Future<void> _save(Declaration declaration) async {
    errorMessage = null;
    try {
      await repository.save(declaration);
      await refresh();
    } catch (error) {
      errorMessage = _cleanError(error);
      notifyListeners();
      rethrow;
    }
  }

  SignatureRecord _createSignature(
    Declaration declaration,
    AppUser currentUser,
    String kind,
  ) {
    final hash = signatureIntegrityService.hashDeclaration(declaration);
    return SignatureRecord(
      uid: currentUser.uid,
      name: currentUser.name,
      dateTime: DateTime.now().toIso8601String(),
      version: declaration.version,
      signatureId: 'sig-${DateTime.now().microsecondsSinceEpoch}',
      hash: hash,
      kind: kind,
    );
  }

  AuditEvent _event(
    String eventName,
    AppUser actor,
    int version,
    String previousState,
    String newState, {
    String observation = '',
  }) =>
      AuditEvent(
        event: eventName,
        userId: actor.uid,
        userName: actor.name,
        dateTime: DateTime.now().toIso8601String(),
        version: version,
        previousState: previousState,
        newState: newState,
        observation: observation,
      );

  AppUser _requireUser() {
    final current = user;
    if (current == null) throw Exception('Debe iniciar sesión.');
    return current;
  }

  void _requireOwner(Declaration declaration, AppUser currentUser) {
    if (declaration.ownerUid != currentUser.uid) {
      throw Exception('La declaración no pertenece a la persona autenticada.');
    }
  }

  void _requireState(Declaration declaration, String state) {
    if (declaration.state != state) {
      throw Exception('La acción requiere el estado $state. Estado actual: ${declaration.state}.');
    }
  }

  String _responsibleFor(String state) {
    switch (state) {
      case 'BORRADOR':
      case 'VALIDADA':
      case 'PENDIENTE_FIRMA_DECLARANTE':
      case 'FIRMADA_POR_DECLARANTE':
      case 'DEVUELTA':
        return 'Persona declarante';
      case 'PENDIENTE_FIRMA_SUPERIOR':
        return 'Superior jerárquico';
      case 'FIRMADA_POR_SUPERIOR':
      case 'ENVIADA_A_RRHH':
      case 'RECIBIDA_RRHH':
        return 'Administración / RR. HH.';
      case 'FINALIZADA':
        return 'Trámite finalizado';
      case 'ANULADA':
        return 'Trámite anulado';
      default:
        return 'Por asignar';
    }
  }

  String _cleanError(Object error) {
    final value = error.toString();
    return value.startsWith('Exception: ')
        ? value.substring('Exception: '.length)
        : value;
  }
}

/// Fachada pública utilizada por las vistas; las acciones se agrupan por responsabilidad.
class AppController extends AppControllerBase
    with DeclarationActions, SignatureActions, ReviewActions, AdminActions {
  AppController({required super.authService, required super.repository});
}
