import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/app_config.dart';
import '../core/status_labels.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/auth_service.dart';
import '../services/declaration_repository.dart';
import '../services/signature_integrity_service.dart';
import '../services/validation_service.dart';
part 'admin_actions.dart';
part 'declaration_actions.dart';
part 'review_actions.dart';
part 'signature_actions.dart';

/// Define la lógica compartida del controlador de DeclaraHorario.
/// Coordina la sesión, las declaraciones y las transiciones del trámite.
/// Proporciona validaciones y utilidades a las acciones de cada rol.
abstract class AppControllerBase extends ChangeNotifier {
  /// Crea una instancia de AppControllerBase.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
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

  /// Indica la condición representada por isDemo.
  /// Evalúa los datos y el estado actuales del objeto.
  /// Devuelve un valor que se utiliza en las validaciones o en la interfaz.
  bool get isDemo => !AppConfig.useFirebase;

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _declarationSubscription?.cancel();
    super.dispose();
  }

  /// Inicia una sesión con las credenciales o el rol de prueba recibido.
  /// Comprueba los datos de acceso mediante el servicio correspondiente.
  /// Devuelve el usuario autenticado o informa el motivo del rechazo.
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
      if (user!.role == UserRole.admin && !isDemo) {
        try { await repository.syncCampusDirectory(); } catch (error) { debugPrint('[DECLARAHORARIO][DIRECTORY] No se pudo sincronizar el directorio: $error'); }
      }
      final period = await repository.getActivePeriod();
      activePeriod = (period['name'] ?? AppConfig.demoPeriod).toString();
      final availablePeriods = await repository.listPeriods(acceptingOnly: true);
      periodActive = availablePeriods.isNotEmpty || period['active'] == true;
      await refresh();
      await _declarationSubscription?.cancel();
      _declarationSubscription = repository.watchFor(user!).listen(
        (items) { declarations = items; notifyListeners(); },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[DECLARAHORARIO][WATCH_FOR] Falló la suscripción de declaraciones: $error');
          debugPrintStack(label: 'Origen del error en watchFor', stackTrace: stackTrace);
          errorMessage = _cleanError(error);
          notifyListeners();
        },
      );
    } catch (error) {
      user = null;
      errorMessage = _cleanError(error);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Cierra la sesión de la persona usuaria actual.
  /// Ejecuta la operación en el servicio de autenticación configurado.
  /// Permite limpiar el estado de acceso en la aplicación.
  Future<void> signOut() async {
    await _declarationSubscription?.cancel();
    _declarationSubscription = null;
    await authService.signOut();
    user = null;
    declarations = [];
    errorMessage = null;
    notifyListeners();
  }

  /// Actualiza las declaraciones y los datos vinculados a la sesión.
  /// Comprueba que haya una persona usuaria activa antes de consultar.
  /// Notifica a la interfaz cuando la información se actualiza.
  Future<void> refresh() async {
    final currentUser = user;
    if (currentUser == null) return;
    declarations = await repository.listFor(currentUser);
    notifyListeners();
  }

  /// Cambia una declaración al estado indicado.
  /// Prepara el responsable y los datos de auditoría de la transición.
  /// Guarda el nuevo estado junto con el evento correspondiente.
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

  /// Guarda una declaración en el repositorio configurado.
  /// Aplica la persistencia correspondiente al modo de ejecución.
  /// Actualiza la colección visible y notifica los cambios.
  Future<void> _save(Declaration declaration) async {
    errorMessage = null;
    try {
      try {
        await repository.save(declaration);
        debugPrint('[DECLARAHORARIO][SAVE] repository.save completado. Estado: ${declaration.state}');
      } catch (error, stackTrace) {
        debugPrint('[DECLARAHORARIO][SAVE] Falló repository.save: $error');
        debugPrintStack(label: 'Origen del error en repository.save', stackTrace: stackTrace);
        rethrow;
      }

      try {
        await refresh();
        debugPrint('[DECLARAHORARIO][REFRESH] La lista de declaraciones se actualizó correctamente.');
      } catch (error, stackTrace) {
        debugPrint('[DECLARAHORARIO][REFRESH] Falló refresh/listFor después del guardado: $error');
        debugPrintStack(label: 'Origen del error en refresh/listFor', stackTrace: stackTrace);
        rethrow;
      }
    } catch (error) {
      errorMessage = _cleanError(error);
      notifyListeners();
      rethrow;
    }
  }

  /// Construye el registro de una firma para una versión.
  /// Incluye identidad, fecha, tipo de firma e información de integridad.
  /// Devuelve el registro que se incorpora al trámite.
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

  /// Construye un evento de auditoría para el trámite.
  /// Incluye actor, versión, estados y observación cuando corresponde.
  /// Devuelve el evento que conserva la trazabilidad.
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

  /// Obtiene la persona usuaria de la sesión actual.
  /// Rechaza la operación cuando no existe una sesión válida.
  /// Devuelve el perfil que utiliza el controlador para comprobar permisos.
  AppUser _requireUser() {
    final current = user;
    if (current == null) throw Exception('Debe iniciar sesión.');
    return current;
  }

  /// Comprueba que la declaración pertenezca al usuario actual.
  /// Compara el identificador del propietario con la sesión activa.
  /// Interrumpe la operación cuando el trámite pertenece a otra persona.
  void _requireOwner(Declaration declaration, AppUser currentUser) {
    if (declaration.ownerUid != currentUser.uid) {
      throw Exception('La declaración no pertenece a la persona autenticada.');
    }
  }

  /// Comprueba el rol, la sede, la unidad y la asignación del superior.
  /// Compara los datos del trámite con el perfil autenticado.
  /// Impide actuar sobre declaraciones fuera de su responsabilidad.
  void _requireSupervisorScope(Declaration declaration, AppUser currentUser) {
    if (currentUser.role != UserRole.supervisor) {
      throw Exception('Esta acción requiere el rol de superior jerárquico.');
    }
    if (declaration.supervisorUid != currentUser.uid) {
      throw Exception('Esta declaración no está asignada a su usuario.');
    }
    if (declaration.campusId != currentUser.campusId) {
      throw Exception('La declaración pertenece a otra sede.');
    }
    if (currentUser.unit.trim().isEmpty || declaration.unit.trim() != currentUser.unit.trim()) {
      throw Exception('Solo puede gestionar declaraciones de su unidad asignada.');
    }
  }

  /// Comprueba que la declaración tenga el estado requerido.
  /// Compara el estado actual con la condición de la acción.
  /// Rechaza transiciones que no corresponden al flujo permitido.
  void _requireState(Declaration declaration, String state) {
    if (declaration.state != state) {
      throw Exception("Esta acción requiere el estado ${StatusLabels.forState(state)}. Estado actual: ${StatusLabels.forState(declaration.state)}.");
    }
  }

  /// Determina la persona o área responsable según el estado.
  /// Interpreta el estado actual del trámite.
  /// Devuelve la etiqueta utilizada para mostrar la responsabilidad.
  String _responsibleFor(String state) {
    switch (state) {
      case 'PENDIENTE_ACEPTACION':
      case 'BORRADOR':
      case 'VALIDADA':
      case 'PENDIENTE_FIRMA_DECLARANTE':
      case 'FIRMADA_POR_DECLARANTE':
      case 'DEVUELTA':
        return 'Persona declarante';
      case 'RECHAZADA_POR_DECLARANTE':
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

  /// Prepara un error técnico para mostrarlo de forma comprensible.
  /// Elimina prefijos o detalles redundantes del mensaje recibido.
  /// Devuelve el texto usado por los avisos de la interfaz.
  String _cleanError(Object error) {
    final value = error.toString();
    return value.startsWith('Exception: ')
        ? value.substring('Exception: '.length)
        : value;
  }
}

/// Reúne las acciones utilizadas por las pantallas de la aplicación.
/// Combina las operaciones de declaraciones, firmas, revisión y administración.
/// Expone un controlador único para manejar el flujo de trabajo.
class AppController extends AppControllerBase
    with DeclarationActions, SignatureActions, ReviewActions, AdminActions {
  /// Crea una instancia de AppController.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  AppController({required super.authService, required super.repository});
}
