import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';

/// Administra la persistencia y consulta de datos del sistema.
/// Comunica la aplicación con Firestore y el almacenamiento local de demostración.
/// Gestiona declaraciones, períodos, perfiles, aulas y reservas.
class DeclarationRepository {
  /// Crea una instancia de DeclarationRepository.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  DeclarationRepository({required this.useFirebase});

  final bool useFirebase;
  static const String _localKey = 'declarahorario.declarations.v1';
  static const String _localPeriodKey = 'declarahorario.period.name';
  static const String _localPeriodEnabledKey = 'declarahorario.period.enabled';
  static const String _localPeriodsKey = 'declarahorario.periods.v1';
  static const String _localUnitsKey = 'declarahorario.units.v1';
  static const String _localClassroomsKey = 'declarahorario.classrooms.v1';
  static const String _localClassroomRequestsKey = 'declarahorario.classroomRequests.v1';
  static const List<String> _classroomDays = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
  /// Obtiene el valor calculado de _fixedClassroomHours.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  static List<Map<String, String>> get _fixedClassroomHours => _classroomDays.map((day) => <String, String>{'day': day, 'startTime': '07:00', 'endTime': '20:00'}).toList();
  /// Obtiene el valor calculado de _firestore.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  /// Obtiene el valor calculado de _storage.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  FirebaseStorage get _storage => FirebaseStorage.instance;


  /// Obtiene el período predeterminado y sus fechas.
  /// Consulta la fuente de datos correspondiente al modo de ejecución.
  /// Devuelve los datos que utilizan el formulario y la agenda.
  Future<Map<String, dynamic>> getActivePeriod() async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPeriodsKey);
      final periods = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final savedName = prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod;
      final current = periods.where((item) => item['id'] == prefs.getString('declarahorario.period.id')).toList();
      final byName = periods.where((item) => item['name'] == savedName).toList();
      if (current.isNotEmpty) return current.first;
      if (byName.isNotEmpty) return byName.first;
      return {
        'id': _periodId(savedName),
        'periodId': _periodId(savedName),
        'name': savedName,
        'active': prefs.getBool(_localPeriodEnabledKey) ?? true,
        'startDate': '2026-07-01',
        'endDate': '2026-12-05',
      };
    }

    final currentSnapshot = await _firestore.collection('periods').doc('current').get();
    if (!currentSnapshot.exists || currentSnapshot.data() == null) {
      final periods = await listPeriods();
      final open = periods.where((item) => item['active'] == true).toList();
      if (open.isNotEmpty) return open.first;
      return {'id': '', 'periodId': '', 'name': AppConfig.demoPeriod, 'active': false, 'startDate': '', 'endDate': ''};
    }
    final current = Map<String, dynamic>.from(currentSnapshot.data()!);
    final id = (current['periodId'] ?? _periodId((current['name'] ?? '').toString())).toString();
    final selected = await _firestore.collection('periods').doc(id).get();
    final selectedData = selected.data() ?? <String, dynamic>{};
    return <String, dynamic>{
      'id': id,
      ...selectedData,
      ...current,
      'id': id,
      'periodId': id,
      'name': current['name'] ?? selectedData['name'] ?? AppConfig.demoPeriod,
      'active': current['active'] ?? selectedData['active'] ?? false,
      'startDate': current['startDate'] ?? selectedData['startDate'] ?? '',
      'endDate': current['endDate'] ?? selectedData['endDate'] ?? '',
    };
  }

  /// Guarda un período académico con nombre, fechas y disponibilidad.
  /// Valida los datos del período antes de persistirlos.
  /// Actualiza la configuración de períodos sin borrar los demás ciclos.
  Future<void> savePeriod({
    String id = '',
    required String name,
    required String startDate,
    required String endDate,
    required bool acceptingDeclarations,
    bool makeDefault = true,
  }) async {
    final cleanName = name.trim();
    final cleanStart = startDate.trim();
    final cleanEnd = endDate.trim();
    if (cleanName.isEmpty) throw Exception('Digite el nombre del período.');
    final start = DateTime.tryParse(cleanStart);
    final end = DateTime.tryParse(cleanEnd);
    if (start == null || end == null) throw Exception('Seleccione las fechas de inicio y finalización del período.');
    if (end.isBefore(start)) throw Exception('La fecha de finalización no puede ser anterior a la fecha de inicio.');
    final periodId = id.trim().isEmpty ? _periodId(cleanName) : id.trim();
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'periodId': periodId,
      'name': cleanName,
      'active': acceptingDeclarations,
      'acceptingDeclarations': acceptingDeclarations,
      'startDate': cleanStart,
      'endDate': cleanEnd,
      'updatedAt': now,
    };

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPeriodsKey);
      final periods = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final index = periods.indexWhere((item) => item['id'] == periodId);
      final stored = <String, dynamic>{'id': periodId, ...data};
      if (index < 0) {
        periods.add(stored);
      } else {
        periods[index] = stored;
      }
      await prefs.setString(_localPeriodsKey, jsonEncode(periods));
      if (makeDefault || prefs.getString('declarahorario.period.id') == periodId) {
        await prefs.setString('declarahorario.period.id', periodId);
        await prefs.setString(_localPeriodKey, cleanName);
        await prefs.setBool(_localPeriodEnabledKey, acceptingDeclarations);
      }
      return;
    }

    await _firestore.collection('periods').doc(periodId).set(data, SetOptions(merge: true));
    final currentRef = _firestore.collection('periods').doc('current');
    final currentSnapshot = await currentRef.get();
    final currentId = (currentSnapshot.data()?['periodId'] ?? '').toString();
    if (makeDefault || !currentSnapshot.exists || currentId == periodId) {
      if (!acceptingDeclarations && currentId == periodId) {
        final others = await _firestore.collection('periods').get();
        final openPeriods = others.docs
            .where((doc) => doc.id != 'current' && doc.id != periodId && doc.data()['active'] == true)
            .toList()
          ..sort((a, b) => (b.data()['startDate'] ?? '').toString().compareTo((a.data()['startDate'] ?? '').toString()));
        if (openPeriods.isNotEmpty) {
          final next = <String, dynamic>{'periodId': openPeriods.first.id, ...openPeriods.first.data()};
          await currentRef.set({...next, 'updatedAt': now}, SetOptions(merge: true));
        } else {
          await currentRef.set({...data, 'periodId': periodId, 'updatedAt': now}, SetOptions(merge: true));
        }
      } else {
        await currentRef.set({...data, 'periodId': periodId, 'updatedAt': now}, SetOptions(merge: true));
      }
    }
  }

  /// Actualiza el período predeterminado y su disponibilidad.
  /// Guarda la configuración en el origen de datos activo.
  /// Mantiene la compatibilidad con el período utilizado por versiones anteriores.
  Future<void> saveActivePeriod(String name, bool enabled) async {
    final current = await getActivePeriod();
    final sameName = (current['name'] ?? '').toString() == name.trim();
    await savePeriod(
      id: sameName ? (current['id'] ?? '').toString() : '',
      name: name,
      startDate: (current['startDate'] ?? '').toString(),
      endDate: (current['endDate'] ?? '').toString(),
      acceptingDeclarations: enabled,
      makeDefault: true,
    );
  }

  /// Consulta los períodos académicos registrados.
  /// Aplica el filtro solicitado para mostrar los períodos permitidos.
  /// Devuelve los ciclos que puede seleccionar la interfaz.
  Future<List<Map<String, dynamic>>> listPeriods({bool acceptingOnly = false}) async {
    List<Map<String, dynamic>> result;
    Map<String, dynamic>? current;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPeriodsKey);
      if (raw == null) {
        result = <Map<String, dynamic>>[{
          'id': _periodId(prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod),
          'periodId': _periodId(prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod),
          'name': prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod,
          'active': prefs.getBool(_localPeriodEnabledKey) ?? true,
          'acceptingDeclarations': prefs.getBool(_localPeriodEnabledKey) ?? true,
          'startDate': '2026-07-01',
          'endDate': '2026-12-05',
        }];
      } else {
        result = (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      }
    } else {
      final snapshot = await _firestore.collection('periods').get();
      result = snapshot.docs.where((doc) => doc.id != 'current')
          .map((doc) => <String, dynamic>{'id': doc.id, 'periodId': doc.id, ...doc.data()}).toList();
      final currentSnapshot = await _firestore.collection('periods').doc('current').get();
      if (currentSnapshot.exists) current = currentSnapshot.data();
      if (current != null) {
        final currentId = (current['periodId'] ?? '').toString();
        final index = result.indexWhere((item) => item['id'] == currentId);
        if (index >= 0) {
          result[index] = <String, dynamic>{
            ...result[index],
            if ((result[index]['name'] ?? '').toString().isEmpty && current['name'] != null) 'name': current['name'],
            if ((result[index]['startDate'] ?? '').toString().isEmpty && current['startDate'] != null) 'startDate': current['startDate'],
            if ((result[index]['endDate'] ?? '').toString().isEmpty && current['endDate'] != null) 'endDate': current['endDate'],
            if (!result[index].containsKey('active') && current['active'] != null) 'active': current['active'],
            if (!result[index].containsKey('acceptingDeclarations') && current['active'] != null) 'acceptingDeclarations': current['active'],
          };
        } else if (currentId.isNotEmpty && (current['name'] ?? '').toString().isNotEmpty) {
          result.add(<String, dynamic>{'id': currentId, 'periodId': currentId, ...current});
        }
      }
    }
    if (acceptingOnly) {
      result = result.where((item) => item['active'] == true || item['acceptingDeclarations'] == true).toList();
    }
    result.sort((a, b) {
      final startA = (a['startDate'] ?? '').toString();
      final startB = (b['startDate'] ?? '').toString();
      if (startA.isNotEmpty && startB.isNotEmpty) return startB.compareTo(startA);
      return (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString());
    });
    return result;
  }

  /// Comprueba si un período acepta nuevas declaraciones.
  /// Considera el estado de apertura y la disponibilidad de recepción.
  /// Devuelve un valor que controla la creación de borradores.
  Future<bool> isPeriodOpen({String id = '', String name = ''}) async {
    final period = await findPeriod(id: id, name: name);
    return period != null && (period['active'] == true || period['acceptingDeclarations'] == true);
  }

  /// Busca un período por identificador o nombre.
  /// Compara los datos disponibles en el catálogo de períodos.
  /// Devuelve el período coincidente o un resultado vacío.
  Future<Map<String, dynamic>?> findPeriod({String id = '', String name = ''}) async {
    final periods = await listPeriods();
    for (final period in periods) {
      if ((id.trim().isNotEmpty && (period['id'] ?? period['periodId']).toString() == id.trim()) ||
          (name.trim().isNotEmpty && (period['name'] ?? '').toString() == name.trim())) {
        return period;
      }
    }
    return null;
  }

  /// Genera el identificador normalizado de un período.
  /// Transforma el nombre del ciclo en una clave estable.
  /// Permite asociar las declaraciones y reservas con ese período.
  String _periodId(String value) => value.trim().toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');

  /// Consulta las unidades académicas y administrativas disponibles.
  /// Lee el catálogo según el modo de persistencia configurado.
  /// Devuelve las opciones utilizadas por perfiles y declaraciones.
  Future<List<String>> listUnits() async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_localUnitsKey) ?? <String>[];
      return _uniqueUnits(saved);
    }
    final snapshot = await _firestore.collection('units').get();
    final names = snapshot.docs
        .map((doc) => (doc.data()['name'] ?? '').toString().trim())
        .toList();
    return _uniqueUnits(names);
  }

  /// Elimina unidades duplicadas según sus nombres normalizados.
  /// Conserva una denominación representativa para cada opción.
  /// Devuelve la lista de unidades que muestra el selector.
  List<String> _uniqueUnits(Iterable<String> names) {
    final unique = <String, String>{};
    for (final rawName in names) {
      final name = rawName.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (name.isEmpty || _isCampusName(name)) continue;
      unique.putIfAbsent(_unitKey(name), () => name);
    }
    final result = unique.values.toList()..sort();
    return result;
  }

  /// Normaliza el nombre de una unidad para compararlo de forma consistente.
  /// Ignora diferencias de mayúsculas, espacios y tildes.
  /// Devuelve una clave útil para filtrar y validar asignaciones.
  String _unitKey(String value) => value.trim().toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ü', 'u')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Genera el identificador utilizado para guardar una unidad.
  /// Normaliza el nombre para obtener una clave estable.
  /// Devuelve el identificador que se usa en las consultas.
  String _unitId(String value) => _unitKey(value)
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  /// Identifica si el texto corresponde al nombre de una sede.
  /// Compara el valor normalizado con las sedes conocidas.
  /// Evita registrar la sede como si fuera una unidad académica.
  bool _isCampusName(String value) {
    final normalized = value.trim().toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalized == 'sede del sur' || normalized == 'sede del pacifico';
  }

  /// Obtiene las aulas según la sede y el filtro solicitado.
  /// Aplica las condiciones de actividad y acceso que correspondan.
  /// Devuelve los datos que se presentan en el catálogo y la agenda.
  Future<List<Map<String, dynamic>>> listClassrooms({
    String? campusId,
    bool activeOnly = true,
  }) async {
    List<Map<String, dynamic>> classrooms;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomsKey);
      classrooms = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('classrooms');
      if (campusId != null && campusId.trim().isNotEmpty) {
        query = query.where('campusId', isEqualTo: campusId.trim());
      }
      final snapshot = await query.get();
      classrooms = snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
    }
    classrooms = classrooms.where((room) {
      if (campusId != null && campusId.trim().isNotEmpty &&
          room['campusId'] != campusId.trim()) return false;
      if (activeOnly && room['active'] != true) return false;
      return true;
    }).toList();
    classrooms.sort((a, b) =>
        (a['name'] ?? '').toString().toLowerCase().compareTo(
            (b['name'] ?? '').toString().toLowerCase()));
    return classrooms;
  }

  /// Crea o actualiza los datos de un aula.
  /// Comprueba los parámetros requeridos para registrar el espacio.
  /// Guarda el aula en la fuente de datos correspondiente.
  Future<void> saveClassroom({
    String id = '',
    required String name,
    required String campusId,
    required String building,
    required int capacity,
    required List<Map<String, String>> weeklyHours,
    required bool active,
  }) async {
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    const campusNames = {'sur': 'Sede del Sur', 'pacifico': 'Sede del Pacífico'};
    if (cleanName.isEmpty) throw Exception('Digite el nombre del aula.');
    if (!campusNames.containsKey(campusId)) throw Exception('Seleccione una sede válida.');
    if (capacity < 1 || capacity > 500) throw Exception('La capacidad debe ser entre 1 y 500 personas.');
    // Todas las aulas comparten el horario institucional fijo: lunes a sábado, 07:00–20:00.
    final fixedHours = _fixedClassroomHours;

    final others = await listClassrooms(campusId: campusId, activeOnly: false);
    if (others.any((room) => (room['id'] ?? '').toString() != id &&
        (room['name'] ?? '').toString().trim().toLowerCase() == cleanName.toLowerCase())) {
      throw Exception('Ya existe un aula con ese nombre en la sede seleccionada.');
    }

    final roomId = id.trim().isEmpty ? 'aula-${DateTime.now().microsecondsSinceEpoch}' : id.trim();
    if (id.trim().isNotEmpty) {
      await _ensureApprovedRequestsFit(roomId, campusId, fixedHours);
    }
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'id': roomId,
      'name': cleanName,
      'campusId': campusId,
      'campusName': campusNames[campusId],
      'building': building.trim(),
      'capacity': capacity,
      'weeklyHours': fixedHours.map((slot) => Map<String, String>.from(slot)).toList(),
      'active': active,
      'updatedAt': now,
    };

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomsKey);
      final items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final index = items.indexWhere((room) => room['id'] == roomId);
      if (index >= 0) {
        data['createdAt'] = items[index]['createdAt'] ?? now;
        items[index] = data;
      } else {
        data['createdAt'] = now;
        items.add(data);
      }
      await prefs.setString(_localClassroomsKey, jsonEncode(items));
      return;
    }
    final reference = _firestore.collection('classrooms').doc(roomId);
    final old = await reference.get();
    data['createdAt'] = old.data()?['createdAt'] ?? now;
    await reference.set(data);
  }

  /// Gestiona la operación ensure Approved Requests Fit.
  /// Valida los parámetros y las condiciones necesarias para realizar la operación.
  /// Guarda o devuelve el resultado requerido por las demás capas del sistema.
  Future<void> _ensureApprovedRequestsFit(
    String classroomId,
    String campusId,
    List<Map<String, String>> weeklyHours,
  ) async {
    List<Map<String, dynamic>> requests;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      requests = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
    } else {
      final snapshot = await _firestore.collection('classroomRequests').get();
      requests = snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
    }

    final approved = requests.where((request) =>
        request['classroomId'] == classroomId && request['status'] == 'APROBADA');
    final proposedRoom = <String, dynamic>{
      'id': classroomId,
      'campusId': campusId,
      'active': true,
      'weeklyHours': weeklyHours,
    };
    for (final request in approved) {
      if ((request['campusId'] ?? '').toString() != campusId) {
        throw Exception('No se puede mover el aula a otra sede porque tiene horarios aprobados.');
      }
      _checkRequestAgainstRoom(request, proposedRoom, requests);
    }
  }

  /// Consulta las solicitudes de aula permitidas para el usuario.
  /// Aplica las restricciones de rol, sede, asignación y estado.
  /// Devuelve las reservas que puede utilizar la agenda.
  Future<List<Map<String, dynamic>>> listClassroomRequests(AppUser user) async {
    // Only rebuild the shared index when it is missing or was left incomplete.
    // Rebuilding it on every screen open could briefly block all new reservations.
    var needsAvailabilitySync = false;
    if (useFirebase && user.role == UserRole.admin) {
      final meta = await _firestore.collection('classroomAvailabilityMeta').doc('current').get();
      needsAvailabilitySync = !meta.exists || meta.data()?['ready'] != true ||
          (meta.data()?['schemaVersion'] as num?)?.toInt() != 4;
    }
    List<Map<String, dynamic>> requests;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      requests = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests');
      if (user.role == UserRole.supervisor) {
        query = query
            .where('campusId', isEqualTo: user.campusId)
            .where('supervisorUid', isEqualTo: user.uid);
      } else if (user.role == UserRole.hr) {
        query = query.where('campusId', isEqualTo: user.campusId);
      } else if (user.role == UserRole.declarant) {
        query = query
            .where('campusId', isEqualTo: user.campusId)
            .where('ownerUid', isEqualTo: user.uid);
      }
      final snapshot = await query.get();
      requests = snapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
    }
    requests = requests.where((request) {
      if (user.role == UserRole.supervisor) return request['supervisorUid'] == user.uid;
      if (user.role == UserRole.hr) return request['campusId'] == user.campusId;
      if (user.role != UserRole.admin) return request['ownerUid'] == user.uid && request['campusId'] == user.campusId;
      return true;
    }).toList();
    requests.sort((a, b) => (b['createdAt'] ?? '').toString().compareTo((a['createdAt'] ?? '').toString()));
    // A single initial repair migrates older request documents to the safe index.
    if (useFirebase && user.role == UserRole.admin && needsAvailabilitySync) {
      await _syncClassroomAvailabilityFromRequests(requests);
    }
    return requests;
  }

  /// Actualiza el resultado de una solicitud de aula.
  /// Comprueba los permisos y el estado antes de cambiar la reserva.
  /// Sincroniza el resultado con el índice de disponibilidad.
  @Deprecated('Las reservas se aprueban al finalizar la declaración en RR. HH.')
  Future<void> decideClassroomRequest({
    required String requestId,
    required bool approve,
    required AppUser admin,
    String observation = '',
  }) async {
    throw Exception(
      'Las solicitudes de aula ya no se aprueban por separado. '
      'El aula se reserva definitivamente cuando la declaración queda FINALIZADA.',
    );
  }

  /// Retira un bloque específico de una reserva aprobada.
  /// Valida el permiso y exige el motivo de retiro correspondiente.
  /// Guarda el historial del bloque eliminado y actualiza la disponibilidad.
  Future<void> removeClassroomScheduleBlock({
    required String requestId,
    required Map<String, String> slot,
    required AppUser actor,
    required String reason,
  }) async {
    if (actor.role == UserRole.declarant) {
      throw Exception('Los profesores no pueden retirar horarios aprobados.');
    }
    if (actor.role != UserRole.admin && actor.role != UserRole.supervisor && actor.role != UserRole.hr) {
      throw Exception('No tiene permisos para retirar horarios de aulas.');
    }
    if (reason.trim().isEmpty) throw Exception('Indique el motivo por el que se retira el horario.');
    final now = DateTime.now().toIso8601String();

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      final requests = raw == null ? <Map<String, dynamic>>[] :
          (jsonDecode(raw) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
      final index = requests.indexWhere((item) => item['id'] == requestId);
      if (index < 0) throw Exception('No se encontró la solicitud.');
      final request = requests[index];
      _checkScheduleRemovalPermission(request, actor);
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) throw Exception('Solo se pueden retirar bloques de una solicitud pendiente o aprobada.');
      final blocks = _mapSlots(request['weeklyHours']);
      final blockIndex = blocks.indexWhere((item) => _sameSlot(item, slot));
      if (blockIndex < 0) throw Exception('Ese bloque ya no está reservado. Actualice la pantalla.');
      final original = _mapSlots(request['requestedWeeklyHours'] ?? request['weeklyHours']);
      final removed = _mapRecords(request['removedSlots']);
      removed.add({...slot, 'removedAt': now, 'removedBy': actor.uid, 'removedByName': actor.name, 'reason': reason.trim()});
      blocks.removeAt(blockIndex);
      request['requestedWeeklyHours'] = original;
      request['weeklyHours'] = blocks;
      request['removedSlots'] = removed;
      request['updatedAt'] = now;
      await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
      return;
    }

    final requestRef = _firestore.collection('classroomRequests').doc(requestId);
    final availabilityRef = _firestore.collection('classroomAvailability').doc(requestId);
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final availabilitySnapshot = await transaction.get(availabilityRef);
      if (!requestSnapshot.exists) throw Exception('No se encontró la solicitud.');
      if (!availabilitySnapshot.exists) throw Exception('No existe el registro de disponibilidad. Actualice las reglas y sincronice las solicitudes desde Aulas.');
      final preRequest = requestSnapshot.data()!;
      final roomId = (preRequest['classroomId'] ?? '').toString();
      final lockRef = _firestore.collection('classroomLocks').doc(roomId);
      final lockSnapshot = await transaction.get(lockRef);
      final request = <String, dynamic>{'id': requestSnapshot.id, ...requestSnapshot.data()!};
      _checkScheduleRemovalPermission(request, actor);
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) throw Exception('Solo se pueden retirar bloques de una solicitud pendiente o aprobada.');

      final currentBlocks = _mapSlots(request['weeklyHours']);
      final blockIndex = currentBlocks.indexWhere((item) => _sameSlot(item, slot));
      if (blockIndex < 0) throw Exception('Ese bloque ya no está reservado. Actualice la pantalla.');
      final originalBlocks = _mapSlots(request['requestedWeeklyHours'] ?? request['weeklyHours']);
      final removedBlocks = _mapRecords(request['removedSlots']);
      removedBlocks.add({
        'day': slot['day'],
        'startTime': slot['startTime'],
        'endTime': slot['endTime'],
        'removedAt': now,
        'removedBy': actor.uid,
        'removedByName': actor.name,
        'reason': reason.trim(),
      });
      currentBlocks.removeAt(blockIndex);

      transaction.update(requestRef, {
        'requestedWeeklyHours': originalBlocks,
        'weeklyHours': currentBlocks,
        'removedSlots': removedBlocks,
        'lastRemovalAt': now,
        'lastRemovalBy': actor.uid,
        'lastRemovalByName': actor.name,
        'lastRemovalReason': reason.trim(),
        'updatedAt': now,
      });
      transaction.update(availabilityRef, {
        'weeklyHours': currentBlocks,
        'updatedAt': now,
      });
      final lockRevision = (lockSnapshot.data()?['revision'] as num?)?.toInt() ?? 0;
      transaction.set(lockRef, {
        'campusId': request['campusId'],
        'classroomId': roomId,
        'revision': lockRevision + 1,
        'lastRequestId': requestId,
        'updatedAt': now,
      });
    });
  }

  /// Gestiona la operación check Schedule Removal Permission.
  /// Valida los parámetros y las condiciones necesarias para realizar la operación.
  /// Guarda o devuelve el resultado requerido por las demás capas del sistema.
  void _checkScheduleRemovalPermission(Map<String, dynamic> request, AppUser actor) {
    if (actor.role == UserRole.supervisor && request['supervisorUid'] != actor.uid) {
      throw Exception('Solo puede modificar horarios de los profesores que tiene asignados.');
    }
    if (actor.role == UserRole.hr && request['campusId'] != actor.campusId) {
      throw Exception('Solo puede modificar horarios de su sede.');
    }
  }

  /// Convierte los bloques guardados al formato de la agenda.
  /// Normaliza día, horas e institución de cada elemento.
  /// Devuelve los intervalos que utilizan las validaciones y vistas.
  List<Map<String, String>> _mapSlots(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((item) => Map<String, String>.from(item.map((key, value) => MapEntry(key.toString(), value.toString()))))
      .toList();

  /// Convierte los documentos de Firestore en registros utilizables.
  /// Normaliza campos opcionales y valores de compatibilidad.
  /// Devuelve una lista estructurada para el resto del repositorio.
  List<Map<String, dynamic>> _mapRecords(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(item))
      .toList();

  /// Comprueba si dos bloques representan el mismo intervalo horario.
  /// Compara sus datos normalizados de día e inicio y fin.
  /// Devuelve si los registros corresponden a la misma franja.
  bool _sameSlot(Map<String, String> first, Map<String, String> second) =>
      first['day'] == second['day'] && first['startTime'] == second['startTime'] && first['endTime'] == second['endTime'];

  /// Valida los bloques horarios que forman una solicitud.
  /// Comprueba estructura, horas y restricciones de la agenda.
  /// Devuelve un error cuando los bloques no cumplen las reglas.
  void _validateWeeklySlots(
    List<Map<String, String>> slots, {
    bool enforceDeclarationRestrictions = false,
  }) {
    const days = {'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'};
    final byDay = <String, List<List<int>>>{};
    for (final slot in slots) {
      final day = (slot['day'] ?? '').trim();
      final start = _timeToMinutes(slot['startTime'] ?? '');
      final end = _timeToMinutes(slot['endTime'] ?? '');
      if (!days.contains(day) || start < 0 || end <= start) {
        throw Exception('Revise los días y las horas de los bloques semanales.');
      }
      if (enforceDeclarationRestrictions && (start < 420 || end > 1200)) {
        throw Exception('Los bloques de aula deben estar entre las 07:00 y las 20:00.');
      }
      if (enforceDeclarationRestrictions && start < 780 && end > 720) {
        throw Exception('No se pueden solicitar clases entre las 12:00 y las 13:00.');
      }
      final list = byDay.putIfAbsent(day, () => <List<int>>[]);
      if (list.any((interval) => start < interval[1] && end > interval[0])) {
        throw Exception('Hay bloques solapados el día $day.');
      }
      list.add([start, end]);
    }
    if (enforceDeclarationRestrictions) {
      for (final entry in byDay.entries) {
        final totalMinutes = entry.value.fold<int>(0, (sum, interval) => sum + interval[1] - interval[0]);
        if (totalMinutes > 600) {
          throw Exception('No se pueden solicitar más de 10 horas para el día ${entry.key}.');
        }
      }
    }
  }

  /// Determina el identificador de período asociado a una reserva.
  /// Utiliza el identificador guardado o los datos disponibles para compatibilidad.
  /// Permite comparar reservas dentro del mismo ciclo académico.
  String _effectivePeriodId(Map<String, dynamic> reservation) {
    final id = (reservation['periodId'] ?? '').toString().trim();
    if (id.isNotEmpty) return id;
    final name = (reservation['period'] ?? reservation['periodName'] ?? '').toString().trim();
    return name.isEmpty ? '' : _periodId(name);
  }

  /// Compara una reserva con los horarios propuestos para el aula.
  /// Considera día, intervalo, estado y período de la solicitud.
  /// Rechaza los conflictos que impedirían guardar la reserva.
  void _checkRequestAgainstRoom(Map<String, dynamic> request, Map<String, dynamic> room, List<Map<String, dynamic>> requests) {
    final availability = _fixedClassroomHours;
    final requested = ((request['weeklyHours'] as List?) ?? const [])
        .whereType<Map>().map((slot) => Map<String, String>.from(slot.map((key, value) => MapEntry(key.toString(), value.toString())))).toList();
    _validateWeeklySlots(requested, enforceDeclarationRestrictions: true);
    for (final slot in requested) {
      final start = _timeToMinutes(slot['startTime'] ?? '');
      final end = _timeToMinutes(slot['endTime'] ?? '');
      final fits = availability.any((open) => open['day'] == slot['day'] &&
          _timeToMinutes(open['startTime'] ?? '') <= start && _timeToMinutes(open['endTime'] ?? '') >= end);
      if (!fits) throw Exception('El bloque ${slot['day']} ${slot['startTime']}-${slot['endTime']} está fuera del horario disponible del aula.');
      for (final other in requests) {
        final requestId = (request['id'] ?? request['requestId'] ?? '').toString();
        final otherId = (other['id'] ?? other['requestId'] ?? '').toString();
        if ((requestId.isNotEmpty && otherId == requestId) ||
            !['PENDIENTE', 'APROBADA'].contains(other['status'])) continue;
        final requestPeriod = _effectivePeriodId(request);
        final otherPeriod = _effectivePeriodId(other);
        if (requestPeriod != otherPeriod && (requestPeriod.isNotEmpty || otherPeriod.isNotEmpty)) continue;
        final sameRoom = other['classroomId'] == request['classroomId'];
        final sameProfessor = other['ownerUid'] == request['ownerUid'];
        if (!sameRoom && !sameProfessor) continue;
        final otherSlots = ((other['weeklyHours'] as List?) ?? const [])
            .whereType<Map>().map((item) => Map<String, String>.from(item.map((key, value) => MapEntry(key.toString(), value.toString()))));
        for (final occupied in otherSlots) {
          if (occupied['day'] != slot['day']) continue;
          final occupiedStart = _timeToMinutes(occupied['startTime'] ?? '');
          final occupiedEnd = _timeToMinutes(occupied['endTime'] ?? '');
          if (start < occupiedEnd && end > occupiedStart) {
            if (sameRoom) {
              throw Exception('El aula que solicitaste no está disponible en ese horario o ya fue solicitada.');
            }
            throw Exception('El profesor ya tiene otra solicitud de horario que se cruza el ${slot['day']}.');
          }
        }
      }
    }
  }

  /// Convierte una hora al número de minutos desde medianoche.
  /// Utiliza las partes numéricas del valor horario.
  /// Devuelve el número para validar límites y traslapes.
  int _timeToMinutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return -1;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return -1;
    return hour * 60 + minute;
  }


  /// Agrega la información relacionada con add Unit.
  /// Valida los parámetros y las condiciones necesarias para realizar la operación.
  /// Guarda o devuelve el resultado requerido por las demás capas del sistema.
  Future<void> addUnit(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw Exception('Digite el nombre de la unidad.');
    if (_isCampusName(cleanName)) {
      throw Exception('No registre una sede como unidad académica. La sede se asigna al perfil del usuario.');
    }
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final units = prefs.getStringList(_localUnitsKey) ?? <String>[];
      if (units.any((item) => _unitKey(item) == _unitKey(cleanName))) {
        throw Exception('Esa unidad ya existe en el catálogo.');
      }
      units.add(cleanName.replaceAll(RegExp(r'\s+'), ' '));
      await prefs.setStringList(_localUnitsKey, units);
      return;
    }
    final existingUnits = await listUnits();
    if (existingUnits.any((unit) => _unitKey(unit) == _unitKey(cleanName))) {
      throw Exception('Esa unidad ya existe en el catálogo.');
    }
    final id = _unitId(cleanName);
    if (id.isEmpty) throw Exception('El nombre de la unidad no es válido.');
    await _firestore.collection('units').doc(id).set({
      'name': cleanName.replaceAll(RegExp(r'\s+'), ' '),
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  /// Consulta los perfiles registrados para su administración.
  /// Aplica el alcance de acceso permitido al usuario actual.
  /// Devuelve los perfiles que la interfaz puede mostrar.
  Future<List<Map<String, dynamic>>> listUserProfiles() async {
    if (!useFirebase) return [];
    final snapshot = await _firestore.collection('users').get();
    final profiles = snapshot.docs.map((doc) => <String, dynamic>{
      'uid': doc.id,
      ...doc.data(),
    }).toList();
    profiles.sort((a, b) => (a['name'] ?? a['email'] ?? '').toString().compareTo((b['name'] ?? b['email'] ?? '').toString()));
    return profiles;
  }

  /// Crea la cuenta de autenticación de una persona usuaria.
  /// Valida los datos necesarios para registrar la cuenta.
  /// Devuelve la información que se usa para crear su perfil.
  Future<void> createUserAccount({
    required String name,
    required String identification,
    required String phone,
    required String email,
    required String password,
    required String role,
    required String unit,
    required String supervisorUid,
    required String campusId,
    required String campusName,
  }) async {
    if (!useFirebase) {
      throw Exception('La creación de cuentas requiere configurar Firebase.');
    }

    final admin = FirebaseAuth.instance.currentUser;
    if (admin == null) throw Exception('Inicie sesión como administrador para continuar.');
    final adminSnapshot = await _firestore.collection('users').doc(admin.uid).get();
    final adminProfile = adminSnapshot.data();
    if (!adminSnapshot.exists || adminProfile == null ||
        adminProfile['role'] != 'admin' || adminProfile['active'] != true) {
      throw Exception('Solo un administrador activo puede crear cuentas.');
    }

    final cleanName = name.trim();
    final cleanIdentification = identification.trim();
    final cleanPhone = phone.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanPassword = password;
    final cleanRole = role.trim().toLowerCase();
    final cleanUnit = cleanRole == 'admin' ? 'Administración general' : unit.trim();
    const campuses = <String, String>{
      'sur': 'Sede del Sur',
      'pacifico': 'Sede del Pacífico',
    };
    const allowedRoles = <String>{'declarant', 'supervisor', 'hr', 'admin'};

    if (cleanName.isEmpty) throw Exception('Digite el nombre completo.');
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(cleanEmail)) {
      throw Exception('Digite un correo electrónico válido.');
    }
    if (cleanPassword.length < 8) {
      throw Exception('La contraseña inicial debe tener al menos 8 caracteres.');
    }
    if (!allowedRoles.contains(cleanRole)) throw Exception('Seleccione un rol válido.');
    if (cleanUnit.isEmpty) throw Exception('Seleccione una unidad del catálogo.');
    if (cleanRole == 'declarant' && cleanIdentification.isEmpty) {
      throw Exception('La identificación del profesor es obligatoria.');
    }
    if (cleanRole == 'declarant' && !RegExp(r'^\d+$').hasMatch(cleanIdentification)) {
      throw Exception('La identificación del profesor debe contener solo números.');
    }
    if (cleanRole == 'declarant' && !RegExp(r'^\d{8}$').hasMatch(cleanPhone)) {
      throw Exception('El teléfono del profesor debe contener 8 dígitos.');
    }

    final isAdmin = cleanRole == 'admin';
    final cleanCampusId = isAdmin ? '' : campusId.trim();
    final cleanCampusName = isAdmin ? '' : (campuses[cleanCampusId] ?? '');
    if (!isAdmin && cleanCampusName.isEmpty) throw Exception('Seleccione una sede válida.');

    final cleanSupervisorUid = cleanRole == 'declarant' ? supervisorUid.trim() : '';
    if (cleanRole == 'declarant') {
      if (cleanSupervisorUid.isEmpty) {
        throw Exception('Seleccione un superior jerárquico de la misma sede.');
      }
      final supervisorSnapshot = await _firestore
          .collection('users')
          .doc(cleanSupervisorUid)
          .get();
      final supervisor = supervisorSnapshot.data();
      if (!supervisorSnapshot.exists || supervisor == null ||
          supervisor['role'] != 'supervisor' || supervisor['active'] != true ||
          supervisor['campusId'] != cleanCampusId) {
        throw Exception('El superior debe estar activo y pertenecer a la misma sede.');
      }
    }

    FirebaseApp? secondaryApp;
    FirebaseAuth? secondaryAuth;
    User? createdUser;
    try {
      try {
        secondaryApp = Firebase.app('declaraUserCreation');
      } on FirebaseException {
        secondaryApp = await Firebase.initializeApp(
          name: 'declaraUserCreation',
          options: Firebase.app().options,
        );
      }
      secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: cleanPassword,
      );
      createdUser = credential.user;
      if (createdUser == null) throw Exception('Firebase no devolvió la cuenta creada.');
      await createdUser.updateDisplayName(cleanName);

      final now = DateTime.now().toIso8601String();
      final profile = <String, dynamic>{
        'name': cleanName,
        'email': cleanEmail,
        'identification': cleanIdentification,
        'phone': cleanPhone,
        'role': cleanRole,
        'unit': cleanUnit,
        'active': true,
        'createdAt': now,
        'updatedAt': now,
      };
      if (!isAdmin) {
        profile['campusId'] = cleanCampusId;
        profile['campusName'] = cleanCampusName;
      }
      if (cleanSupervisorUid.isNotEmpty) profile['supervisorUid'] = cleanSupervisorUid;

      // Usa Firestore de la aplicación principal, que conserva la sesión del administrador.
      await _firestore.collection('users').doc(createdUser.uid).set(profile);
    } on FirebaseAuthException catch (error) {
      if (createdUser != null) {
        try { await secondaryAuth?.currentUser?.delete(); } catch (_) {}
      }
      if (error.code == 'email-already-in-use') {
        throw Exception('Ese correo ya está registrado en Firebase Authentication.');
      }
      if (error.code == 'invalid-email') throw Exception('Digite un correo electrónico válido.');
      if (error.code == 'weak-password') throw Exception('La contraseña debe tener al menos 8 caracteres.');
      throw Exception(error.message ?? 'No se pudo crear la cuenta.');
    } catch (error) {
      if (createdUser != null) {
        try { await secondaryAuth?.currentUser?.delete(); } catch (_) {}
      }
      if (error is FirebaseException && error.code == 'permission-denied') {
        throw Exception('Firebase bloqueó el registro del perfil. Revise las reglas de Firestore para administradores.');
      }
      if (error is Exception) rethrow;
      throw Exception('No se pudo crear la cuenta y su perfil.');
    } finally {
      try { await secondaryAuth?.signOut(); } catch (_) {}
      try { await secondaryApp?.delete(); } catch (_) {}
    }
  }

  /// Guarda el perfil asociado a una cuenta autenticada.
  /// Registra rol, sede, unidad y superior según los datos recibidos.
  /// Permite utilizar el perfil para aplicar permisos en la aplicación.
  Future<void> createUserProfile({
    required String uid,
    required String name,
    required String email,
    String identification = '',
    String phone = '',
    required String role,
    required String unit,
    required String supervisorUid,
    required String campusId,
    required String campusName,
  }) async {
    if (!useFirebase) {
      throw Exception('La gestión real de perfiles requiere configurar Firebase.');
    }
    final cleanUid = uid.trim();
    final cleanName = name.trim();
    final cleanEmail = email.trim();
    final cleanIdentification = identification.trim();
    final cleanPhone = phone.trim();
    final cleanCampusId = campusId.trim();
    final cleanCampusName = campusName.trim();
    final normalizedRole = role.trim().toLowerCase();
    final isAdmin = normalizedRole == 'admin' || normalizedRole == 'administrator';
    if (cleanUid.isEmpty || cleanName.isEmpty || cleanEmail.isEmpty) {
      throw Exception('Complete el UID, el nombre y el correo.');
    }
    if (!isAdmin && (cleanCampusId.isEmpty || cleanCampusName.isEmpty)) {
      throw Exception('Seleccione la sede del usuario.');
    }
    if (normalizedRole == 'declarant' && cleanIdentification.isEmpty) {
      throw Exception('La identificación del profesor es obligatoria.');
    }
    if (normalizedRole == 'declarant' && !RegExp(r'^\d+$').hasMatch(cleanIdentification)) {
      throw Exception('La identificación del profesor debe contener solo números.');
    }
    if (normalizedRole == 'declarant' && !RegExp(r'^\d{8}$').hasMatch(cleanPhone)) {
      throw Exception('El teléfono del profesor debe contener 8 dígitos.');
    }
    final reference = _firestore.collection('users').doc(cleanUid);
    final existing = await reference.get();
    if (existing.exists) {
      throw Exception('Ya existe un perfil para ese UID.');
    }
    final profile = <String, dynamic>{
      'name': cleanName,
      'email': cleanEmail,
      'identification': cleanIdentification,
      'phone': cleanPhone,
      'role': normalizedRole,
      'unit': unit.trim(),
      'active': true,
      'createdAt': DateTime.now().toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
    };
    if (supervisorUid.trim().isNotEmpty) {
      profile['supervisorUid'] = supervisorUid.trim();
    }
    if (!isAdmin) {
      profile['campusId'] = cleanCampusId;
      profile['campusName'] = cleanCampusName;
    }
    await reference.set(profile);
  }

  /// Actualiza los datos y las asignaciones de un perfil.
  /// Valida la sede, unidad, rol y superior cuando corresponda.
  /// Guarda los cambios del perfil en Firestore.
  Future<void> updateUserProfile({
    required String uid,
    required String name,
    required String identification,
    required String phone,
    required String role,
    required String unit,
    required String supervisorUid,
    required String campusId,
    required String campusName,
    required bool active,
  }) async {
    if (!useFirebase) {
      throw Exception('La gestión real de perfiles requiere configurar Firebase.');
    }
    final normalizedRole = role.trim().toLowerCase();
    final cleanIdentification = identification.trim();
    final cleanPhone = phone.trim();
    final isAdmin = normalizedRole == 'admin' || normalizedRole == 'administrator';
    if (!isAdmin && (campusId.trim().isEmpty || campusName.trim().isEmpty)) {
      throw Exception('Seleccione la sede del usuario.');
    }
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw Exception('Digite el nombre completo.');
    if (normalizedRole == 'declarant' && cleanIdentification.isEmpty) {
      throw Exception('La identificación del profesor es obligatoria.');
    }
    if (normalizedRole == 'declarant' && !RegExp(r'^\d+$').hasMatch(cleanIdentification)) {
      throw Exception('La identificación del profesor debe contener solo números.');
    }
    if (normalizedRole == 'declarant' && !RegExp(r'^\d{8}$').hasMatch(cleanPhone)) {
      throw Exception('El teléfono del profesor debe contener 8 dígitos.');
    }
    final updates = <String, dynamic>{
      'name': cleanName,
      'identification': cleanIdentification,
      'phone': cleanPhone,
      'role': normalizedRole,
      'unit': unit.trim(),
      'active': active,
      'updatedAt': DateTime.now().toIso8601String(),
      'campusId': isAdmin ? FieldValue.delete() : campusId.trim(),
      'campusName': isAdmin ? FieldValue.delete() : campusName.trim(),
      'supervisorUid': supervisorUid.trim().isEmpty
          ? FieldValue.delete()
          : supervisorUid.trim(),
    };
    await _firestore.collection('users').doc(uid).update(updates);
  }

  /// Obtiene las declaraciones visibles para el usuario y su rol.
  /// Filtra los trámites por propiedad, sede, unidad y asignación.
  /// Devuelve la lista que muestran las bandejas de la aplicación.
  Future<List<Declaration>> listFor(AppUser user) async {
    if (!useFirebase) {
      final all = await _readLocal();
      final sameCampus = user.role == UserRole.admin
          ? all
          : all.where((item) => item.campusId == user.campusId).toList();
      final filtered = sameCampus.where((item) {
        switch (user.role) {
          case UserRole.declarant:
            return item.ownerUid == user.uid;
          case UserRole.supervisor:
            return item.supervisorUid == user.uid &&
                item.unit.trim() == user.unit.trim() &&
                user.unit.trim().isNotEmpty &&
                ['PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'DEVUELTA'].contains(item.state);
          case UserRole.hr:
          case UserRole.admin:
            return true;
        }
      }).toList();
      filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return filtered;
    }

    Query<Map<String, dynamic>> query = _firestore.collection('declarations');
    // El administrador general puede consultar todas las sedes.
    // Los demás roles quedan limitados a la sede asignada en su perfil.
    if (user.role != UserRole.admin) {
      query = query.where('campusId', isEqualTo: user.campusId);
    }
    if (user.role == UserRole.declarant) {
      query = query.where('ownerUid', isEqualTo: user.uid);
    } else if (user.role == UserRole.supervisor) {
      if (user.unit.trim().isEmpty) {
        throw Exception('El perfil del superior no tiene una unidad asignada. Solicite al administrador que la configure.');
      }
      query = query
          .where('supervisorUid', isEqualTo: user.uid)
          .where('unit', isEqualTo: user.unit.trim())
          .where('state', whereIn: ['PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'DEVUELTA']);
    }
    final snapshot = await query.get();
    final result = snapshot.docs
        .map((doc) => Declaration.fromMap({...doc.data(), 'id': doc.id}))
        .toList();
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  /// Escucha los cambios en las declaraciones visibles para el usuario.
  /// Mantiene el alcance de la consulta según el perfil autenticado.
  /// Emite nuevas listas cuando Firestore informa actualizaciones.
  Stream<List<Declaration>> watchFor(AppUser user) {
    if (!useFirebase) return const Stream.empty();
    Query<Map<String, dynamic>> query = _firestore.collection('declarations');
    // El administrador general puede consultar todas las sedes.
    // Los demás roles quedan limitados a la sede asignada en su perfil.
    if (user.role != UserRole.admin) {
      query = query.where('campusId', isEqualTo: user.campusId);
    }
    if (user.role == UserRole.declarant) {
      query = query.where('ownerUid', isEqualTo: user.uid);
    } else if (user.role == UserRole.supervisor) {
      if (user.unit.trim().isEmpty) {
        throw Exception('El perfil del superior no tiene una unidad asignada. Solicite al administrador que la configure.');
      }
      query = query
          .where('supervisorUid', isEqualTo: user.uid)
          .where('unit', isEqualTo: user.unit.trim())
          .where(
            'state',
            whereIn: ['PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'DEVUELTA'],
          );
    }
    return query.snapshots().map((snapshot) {
      final result = snapshot.docs
          .map((doc) => Declaration.fromMap({...doc.data(), 'id': doc.id}))
          .toList();
      result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return result;
    });
  }

  /// Comprueba la disponibilidad de las aulas antes de guardar.
  /// Compara los bloques propuestos con las reservas del mismo período.
  /// Rechaza las solicitudes que entren en conflicto con reservas vigentes.
  Future<void> validateClassroomAvailability({
    required List<Appointment> appointments,
    required String campusId,
    required String ownerUid,
    String declarationId = '',
    String periodId = '',
    String periodName = '',
  }) async {
    if (campusId.trim().isEmpty) {
      throw Exception('Su perfil no tiene una sede asignada. No se guardó el borrador.');
    }

    for (final appointment in appointments) {
      if (appointment.blocks.isNotEmpty && appointment.classroomId.trim().isEmpty) {
        throw Exception('Seleccione un aula del catálogo para cada nombramiento antes de guardar.');
      }
    }
    final needsRoomCheck = appointments.any((appointment) =>
        appointment.classroomId.trim().isNotEmpty && appointment.blocks.isNotEmpty);
    if (!needsRoomCheck) return;

    late final List<Map<String, dynamic>> rooms;
    late final List<Map<String, dynamic>> requests;
    try {
      rooms = await listClassrooms(campusId: campusId, activeOnly: true);
      if (useFirebase) {
        final availability = await _loadClassroomAvailability(campusId: campusId);
        final ownRequests = await _loadOwnedClassroomRequests(
          campusId: campusId,
          ownerUid: ownerUid,
        );
        requests = [...availability, ...ownRequests];
      } else {
        final allRequests = await _loadAllClassroomRequests(campusId: campusId);
        final currentPeriod = await getActivePeriod();
        final defaultId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
        final defaultName = (currentPeriod['name'] ?? '').toString();
        requests = allRequests.map((item) => <String, dynamic>{
          ...item,
          if ((item['periodId'] ?? '').toString().isEmpty && defaultId.isNotEmpty) 'periodId': defaultId,
          if ((item['period'] ?? '').toString().isEmpty && defaultName.isNotEmpty) 'period': defaultName,
        }).toList();
      }
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception(
          'No se pudo comprobar la disponibilidad por permisos de Firestore. '
          'No se guardó el borrador. Publique firestore.rules y confirme que '
          'el perfil esté activo y tenga el campusId correcto.',
        );
      }
      rethrow;
    }

    // A pending or approved request blocks even when it belongs to the declaration
    // currently being edited; only the exact request document is ignored by the checker.
    final blockingRequests = requests.where((request) =>
        ['PENDIENTE', 'APROBADA'].contains(request['status']) &&
        !((request['reservationType'] == 'DRAFT' || request['draftReservation'] == true) &&
          declarationId.trim().isNotEmpty &&
          request['declarationId'] == declarationId.trim())).toList();

    for (final appointment in appointments) {
      if (appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) throw Exception('Seleccione un aula del catálogo para cada nombramiento.');
      final roomMatches = rooms.where((room) => room['id'] == appointment.classroomId);
      if (roomMatches.isEmpty) throw Exception('El aula seleccionada ya no está activa en su sede.');
      final slots = appointment.blocks.map((block) => <String, String>{
        'day': block.day, 'startTime': block.startTime, 'endTime': block.endTime,
      }).toList();
      final proposed = <String, dynamic>{
        'id': '__draft_check__',
        'declarationId': declarationId,
        'periodId': periodId,
        'period': periodName,
        'classroomId': appointment.classroomId,
        'campusId': campusId,
        'ownerUid': ownerUid,
        'weeklyHours': slots,
        'status': 'PENDIENTE',
      };
      _checkRequestAgainstRoom(proposed, roomMatches.first, blockingRequests);
    }
  }

  /// Elimina una declaración propia que aún no fue enviada al superior.
  /// Comprueba el propietario y que el estado permita eliminar el trámite.
  /// Libera las reservas temporales asociadas cuando corresponde.
  Future<void> deleteUnsubmittedDeclaration(
    Declaration declaration, {
    required String ownerUid,
  }) async {
    const removableStates = <String>{
      'BORRADOR',
      'VALIDADA',
      'PENDIENTE_FIRMA_DECLARANTE',
      'FIRMADA_POR_DECLARANTE',
      'DEVUELTA',
    };

    if (ownerUid.trim().isEmpty || declaration.ownerUid != ownerUid) {
      throw Exception('Solo puedes eliminar tus propias declaraciones.');
    }
    if (!removableStates.contains(declaration.state)) {
      throw Exception('Solo puedes eliminar borradores, declaraciones no enviadas al superior o declaraciones devueltas.');
    }

    if (!useFirebase) {
      final allDeclarations = await _readLocal();
      final index = allDeclarations.indexWhere((item) => item.id == declaration.id);
      if (index < 0) throw Exception('La declaración ya no existe. Actualiza la pantalla.');
      final current = allDeclarations[index];
      if (current.ownerUid != ownerUid || !removableStates.contains(current.state)) {
        throw Exception('La declaración cambió de estado y ya no se puede eliminar.');
      }
      allDeclarations.removeAt(index);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localKey, jsonEncode(allDeclarations.map((item) => item.toMap()).toList()));

      final rawRequests = prefs.getString(_localClassroomRequestsKey);
      if (rawRequests != null) {
        final requests = (jsonDecode(rawRequests) as List)
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        final now = DateTime.now().toIso8601String();
        for (final item in requests) {
          if (item['declarationId'] == declaration.id &&
              item['draftReservation'] == true &&
              item['status'] == 'PENDIENTE') {
            item['status'] = 'LIBERADA';
            item['updatedAt'] = now;
            item['decisionObservation'] = 'Reserva liberada porque la persona declarante eliminó el trámite antes de enviarlo al superior.';
          }
        }
        await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
      }
      return;
    }

    final authenticatedUid = FirebaseAuth.instance.currentUser?.uid;
    if (authenticatedUid == null || authenticatedUid != ownerUid) {
      throw Exception('La sesión actual no corresponde al dueño de la declaración.');
    }

    final declarationRef = _firestore.collection('declarations').doc(declaration.id);
    final initialSnapshot = await declarationRef.get();
    if (!initialSnapshot.exists || initialSnapshot.data() == null) {
      throw Exception('La declaración ya no existe. Actualiza la pantalla.');
    }
    final initialData = initialSnapshot.data()!;
    final campusId = (initialData['campusId'] ?? '').toString();
    if ((initialData['ownerUid'] ?? '').toString() != ownerUid ||
        !removableStates.contains((initialData['state'] ?? '').toString())) {
      throw Exception('La declaración cambió de estado y ya no se puede eliminar.');
    }
    if (campusId.isEmpty) throw Exception('La declaración no tiene una sede válida.');

    final availabilityQuery = await _firestore
        .collection('classroomAvailability')
        .where('campusId', isEqualTo: campusId)
        .where('declarationId', isEqualTo: declaration.id)
        .get();
    final discoveredIds = availabilityQuery.docs.map((doc) => doc.id).toSet();

    try {
      await _firestore.runTransaction((transaction) async {
        final freshDeclarationSnapshot = await transaction.get(declarationRef);
        if (!freshDeclarationSnapshot.exists || freshDeclarationSnapshot.data() == null) {
          throw Exception('La declaración ya no existe.');
        }
        final freshDeclaration = Declaration.fromMap({
          ...freshDeclarationSnapshot.data()!,
          'id': freshDeclarationSnapshot.id,
        });
        if (freshDeclaration.ownerUid != ownerUid ||
            !removableStates.contains(freshDeclaration.state)) {
          throw Exception('La declaración cambió de estado y ya no se puede eliminar.');
        }

        final availabilityIds = <String>{
          ...discoveredIds,
          ..._expectedClassroomRequestIds(freshDeclaration),
        }.toList()..sort();
        final availabilitySnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final id in availabilityIds) {
          availabilitySnapshots.add(await transaction.get(
            _firestore.collection('classroomAvailability').doc(id),
          ));
        }
        final activeDrafts = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final snapshot in availabilitySnapshots) {
          final data = snapshot.data();
          if (snapshot.exists &&
              data != null &&
              data['declarationId'] == declaration.id &&
              data['reservationType'] == 'DRAFT' &&
              data['status'] == 'PENDIENTE') {
            activeDrafts.add(snapshot);
          }
        }

        final roomIds = activeDrafts
            .map((snapshot) => (snapshot.data()?['classroomId'] ?? '').toString())
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
        final lockSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        for (final roomId in roomIds) {
          lockSnapshots[roomId] = await transaction.get(
            _firestore.collection('classroomLocks').doc(roomId),
          );
        }

        final now = DateTime.now().toIso8601String();
        for (final snapshot in activeDrafts) {
          transaction.update(snapshot.reference, {
            'status': 'LIBERADA',
            'updatedAt': now,
          });
        }
        for (final roomId in roomIds) {
          final roomAvailability = activeDrafts.where(
            (snapshot) => snapshot.data()?['classroomId'] == roomId,
          ).first;
          final lockSnapshot = lockSnapshots[roomId]!;
          final lockRef = _firestore.collection('classroomLocks').doc(roomId);
          final oldRevision = (lockSnapshot.data()?['revision'] as num?)?.toInt() ?? 0;
          final lockData = <String, dynamic>{
            'campusId': campusId,
            'classroomId': roomId,
            'revision': oldRevision + 1,
            'lastRequestId': roomAvailability.id,
            'updatedAt': now,
          };
          if (lockSnapshot.exists) {
            transaction.update(lockRef, lockData);
          } else {
            transaction.set(lockRef, lockData);
          }
        }
        transaction.delete(declarationRef);
      });
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception('No se pudo eliminar la declaración. Comprueba que firestore.rules esté publicado y que el estado no haya avanzado al superior.');
      }
      rethrow;
    }
  }

  /// Guarda la declaración y sincroniza las reservas relacionadas.
  /// Valida los datos y las condiciones de persistencia aplicables.
  /// Mantiene vinculados el trámite, el período y su disponibilidad.
  Future<void> save(Declaration declaration) async {
    if (!useFirebase) {
      if (declaration.state == 'BORRADOR') {
        await validateClassroomAvailability(
          appointments: declaration.appointments,
          campusId: declaration.campusId,
          ownerUid: declaration.ownerUid,
          declarationId: declaration.id,
          periodId: declaration.periodId,
          periodName: declaration.period,
        );
        await _saveLocalDraftReservations(declaration);
      }
      if (declaration.state == 'PENDIENTE_FIRMA_SUPERIOR') {
        await _syncClassroomRequestsForDeclaration(declaration);
      }
      if (declaration.state == 'FINALIZADA') {
        await _finalizeLocalClassroomRequests(declaration);
      }
      if (declaration.state == 'DEVUELTA' || declaration.state == 'ANULADA') {
        await _releaseLocalClassroomRequests(declaration);
      }
      final all = await _readLocal();
      final index = all.indexWhere((item) => item.id == declaration.id);
      if (index < 0) { all.add(declaration); } else { all[index] = declaration; }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localKey, jsonEncode(all.map((item) => item.toMap()).toList()));
      return;
    }

    if (declaration.state == 'BORRADOR') {
      // The form checks before closing. Recheck and reserve atomically here too,
      // because two professors may have the form open at the same time.
      await validateClassroomAvailability(
        appointments: declaration.appointments,
        campusId: declaration.campusId,
        ownerUid: declaration.ownerUid,
        declarationId: declaration.id,
        periodId: declaration.periodId,
        periodName: declaration.period,
      );
      await _saveDraftWithClassroomReservations(declaration);
      return;
    }

    if (declaration.state == 'PENDIENTE_FIRMA_SUPERIOR') {
      await _saveSubmissionAtomically(declaration);
      return;
    }

    if (declaration.state == 'FINALIZADA') {
      await _finalizeClassroomRequestsAtomically(declaration);
      return;
    }

    if (declaration.state == 'DEVUELTA' || declaration.state == 'ANULADA') {
      await _saveReturnedOrCancelledAndReleaseReservations(declaration);
      return;
    }

    await _firestore.collection('declarations').doc(declaration.id).set(declaration.toMap());
  }

  /// Finaliza las solicitudes de aula dentro de una operación atómica.
  /// Coordina las escrituras relacionadas con la declaración y las reservas.
  /// Evita dejar estados parciales cuando la operación falla.
  Future<void> _finalizeClassroomRequestsAtomically(Declaration declaration) async {
    final expectedIds = _expectedClassroomRequestIds(declaration);
    final requestItems = await _requestsForDeclarationTransition(declaration, 'FINALIZADA');
    final byId = <String, Map<String, dynamic>>{
      for (final item in requestItems)
        if ((item['id'] ?? '').toString().isNotEmpty)
          (item['id'] ?? '').toString(): item,
    };

    // Do not finalize if even one classroom reservation for this version is missing.
    final missingIds = expectedIds.where((id) => !byId.containsKey(id)).toList();
    if (missingIds.isNotEmpty) {
      throw Exception(
        'Faltan solicitudes de aula para esta versión. No se finalizó la declaración para evitar un horario inconsistente. Abra Aulas como administrador para sincronizar la agenda y revise la declaración.',
      );
    }

    final matching = expectedIds.map((id) => byId[id]!).toList();
    for (final request in matching) {
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) {
        throw Exception(
          'Una reserva de esta declaración ya no está activa. Revise su estado antes de finalizar.',
        );
      }
    }

    final declarationRef = _firestore.collection('declarations').doc(declaration.id);
    final now = DateTime.now().toIso8601String();
    final actorUid = declaration.events.isNotEmpty ? declaration.events.last.userId : '';
    final matchingReferences = matching.map((item) =>
      _firestore.collection('classroomRequests').doc((item['id'] ?? '').toString())
    ).toList();
    final availabilityReferences = matching.map((item) =>
      _firestore.collection('classroomAvailability').doc((item['id'] ?? '').toString())
    ).toList();

    await _firestore.runTransaction((transaction) async {
      final declarationSnapshot = await transaction.get(declarationRef);
      if (!declarationSnapshot.exists) throw Exception('La declaración ya no existe.');
      final liveRequests = <DocumentSnapshot<Map<String, dynamic>>>[];
      final liveAvailability = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final reference in matchingReferences) {
        liveRequests.add(await transaction.get(reference));
      }
      for (final reference in availabilityReferences) {
        liveAvailability.add(await transaction.get(reference));
      }

      for (var index = 0; index < liveRequests.length; index++) {
        final requestSnapshot = liveRequests[index];
        if (!requestSnapshot.exists) {
          throw Exception('Falta una solicitud de aula. No se finalizó la declaración.');
        }
        if (!liveAvailability[index].exists) {
          throw Exception(
            'Falta el registro de disponibilidad de un aula. Sincronice la agenda desde la cuenta administradora antes de finalizar.',
          );
        }
        final request = requestSnapshot.data()!;
        if (request['declarationId'] != declaration.id ||
            (request['declarationVersion'] as num?)?.toInt() != declaration.version) {
          throw Exception('Una reserva pertenece a otra versión de la declaración. Actualice la pantalla.');
        }
        if (request['status'] == 'PENDIENTE') {
          transaction.update(matchingReferences[index], {
            'status': 'APROBADA',
            'updatedAt': now,
            'decisionBy': actorUid,
            'decisionAt': now,
            'decisionObservation': 'Aprobada automáticamente al finalizar la declaración en RR. HH.',
          });
          transaction.update(availabilityReferences[index], {
            'status': 'APROBADA',
            'updatedAt': now,
          });
        } else if (request['status'] != 'APROBADA') {
          throw Exception('Una reserva de esta declaración ya no está pendiente. Revise su estado antes de finalizar.');
        }
      }
      transaction.set(declarationRef, declaration.toMap());
    });
  }

  /// Guarda la devolución o anulación y libera las reservas relacionadas.
  /// Actualiza los estados asociados al trámite.
  /// Mantiene la agenda coherente con el resultado de la declaración.
  Future<void> _saveReturnedOrCancelledAndReleaseReservations(Declaration declaration) async {
    final expectedIds = _expectedClassroomRequestIds(declaration);
    final requestItems = await _requestsForDeclarationTransition(declaration, declaration.state);
    final byId = <String, Map<String, dynamic>>{
      for (final item in requestItems)
        if ((item['id'] ?? '').toString().isNotEmpty)
          (item['id'] ?? '').toString(): item,
    };
    final missingIds = expectedIds.where((id) => !byId.containsKey(id)).toList();
    if (missingIds.isNotEmpty) {
      throw Exception(
        'No se encontraron todas las reservas provisionales de esta versión. No se cambió el estado de la declaración.',
      );
    }
    final pending = expectedIds.map((id) => byId[id]!).toList();
    if (pending.any((request) => request['status'] != 'PENDIENTE')) {
      throw Exception(
        'Una o más reservas ya no están pendientes. Actualice la declaración antes de devolverla o anularla.',
      );
    }

    final declarationRef = _firestore.collection('declarations').doc(declaration.id);
    final now = DateTime.now().toIso8601String();
    final actorUid = declaration.events.isNotEmpty ? declaration.events.last.userId : '';
    final requestRefs = pending.map((item) =>
      _firestore.collection('classroomRequests').doc((item['id'] ?? '').toString())
    ).toList();
    final availabilityRefs = pending.map((item) =>
      _firestore.collection('classroomAvailability').doc((item['id'] ?? '').toString())
    ).toList();
    final roomIds = pending.map((item) => (item['classroomId'] ?? '').toString())
      .where((id) => id.isNotEmpty).toSet().toList()..sort();
    final lockRefs = roomIds.map((id) => _firestore.collection('classroomLocks').doc(id)).toList();

    await _firestore.runTransaction((transaction) async {
      final declarationSnapshot = await transaction.get(declarationRef);
      if (!declarationSnapshot.exists) throw Exception('La declaración ya no existe.');
      final requestSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      final availabilitySnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      final lockSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final reference in requestRefs) {
        requestSnapshots.add(await transaction.get(reference));
      }
      for (final reference in availabilityRefs) {
        availabilitySnapshots.add(await transaction.get(reference));
      }
      for (final reference in lockRefs) {
        lockSnapshots.add(await transaction.get(reference));
      }

      for (var index = 0; index < requestSnapshots.length; index++) {
        if (!requestSnapshots[index].exists || !availabilitySnapshots[index].exists) {
          throw Exception('No se encontró el registro completo de una reserva. No se cambió el estado de la declaración.');
        }
        if (requestSnapshots[index].data()?['status'] != 'PENDIENTE') {
          throw Exception('Una reserva ya cambió de estado. Actualice la pantalla antes de continuar.');
        }
      }

      for (var index = 0; index < requestSnapshots.length; index++) {
        transaction.update(requestRefs[index], {
          'status': 'LIBERADA',
          'updatedAt': now,
          'decisionBy': actorUid,
          'decisionAt': now,
          'decisionObservation': declaration.state == 'DEVUELTA'
              ? 'Reserva temporal liberada porque la declaración fue devuelta para corrección.'
              : 'Reserva temporal liberada porque la declaración fue anulada.',
        });
        transaction.update(availabilityRefs[index], {
          'status': 'LIBERADA',
          'updatedAt': now,
        });
      }
      for (var index = 0; index < roomIds.length; index++) {
        final roomId = roomIds[index];
        final existing = lockSnapshots[index];
        final oldRevision = (existing.data()?['revision'] as num?)?.toInt() ?? 0;
        final roomRequest = pending.firstWhere((item) => item['classroomId'] == roomId);
        transaction.set(lockRefs[index], {
          'campusId': declaration.campusId,
          'classroomId': roomId,
          'revision': oldRevision + 1,
          'lastRequestId': roomRequest['id'],
          'updatedAt': now,
        });
      }
      transaction.set(declarationRef, declaration.toMap());
    });
  }

  /// Obtiene los identificadores de las reservas esperadas para la declaración.
  /// Compara los nombramientos y bloques que deben mantenerse reservados.
  /// Permite sincronizar solicitudes con el trámite actual.
  List<String> _expectedClassroomRequestIds(Declaration declaration) {
    final ids = <String>[];
    for (var index = 0; index < declaration.appointments.length; index++) {
      final appointment = declaration.appointments[index];
      if (appointment.isExternal || appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) {
        throw Exception('Uno de los nombramientos no tiene un aula seleccionada. Corrija el formulario antes de continuar.');
      }
      ids.add('decl-${declaration.id}-v${declaration.version}-a$index');
    }
    return ids;
  }

  /// Prepara las solicitudes de aula que cambian con el estado de la declaración.
  /// Relaciona el trámite con sus reservas asociadas.
  /// Devuelve los cambios necesarios para mantener la disponibilidad.
  Future<List<Map<String, dynamic>>> _requestsForDeclarationTransition(
    Declaration declaration,
    String targetState,
  ) async {
    Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests')
      .where('campusId', isEqualTo: declaration.campusId);
    if (targetState == 'DEVUELTA') {
      final actorUid = declaration.events.isNotEmpty ? declaration.events.last.userId : '';
      if (actorUid.isEmpty) throw Exception('No se pudo identificar al superior que devolvió la declaración.');
      query = query.where('supervisorUid', isEqualTo: actorUid);
    }
    final snapshot = await query.get();
    return snapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
      .where((item) => item['declarationId'] == declaration.id)
      .toList();
  }

  /// Actualiza las solicitudes locales para reflejar el cierre o aprobación.
  /// Aplica los cambios sobre los datos de demostración.
  /// Mantiene las reservas alineadas con el estado del trámite.
  Future<void> _finalizeLocalClassroomRequests(Declaration declaration) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localClassroomRequestsKey);
    final requests = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
      .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final expectedIds = _expectedClassroomRequestIds(declaration);
    final byId = <String, Map<String, dynamic>>{
      for (final item in requests)
        if ((item['id'] ?? '').toString().isNotEmpty)
          (item['id'] ?? '').toString(): item,
    };
    if (expectedIds.any((id) => !byId.containsKey(id))) {
      throw Exception('Faltan solicitudes de aula de esta versión. No se finalizó la declaración.');
    }
    final now = DateTime.now().toIso8601String();
    for (final id in expectedIds) {
      final request = byId[id]!;
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) {
        throw Exception('Una reserva ya no está activa. Revise su estado antes de finalizar.');
      }
      if (request['status'] == 'PENDIENTE') {
        request['status'] = 'APROBADA';
        request['updatedAt'] = now;
        request['decisionObservation'] = 'Aprobada automáticamente al finalizar la declaración en RR. HH.';
      }
    }
    await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
  }

  /// Libera las reservas temporales de la versión local.
  /// Busca las solicitudes vinculadas a la declaración indicada.
  /// Actualiza la disponibilidad para que el horario vuelva a mostrarse libre.
  Future<void> _releaseLocalClassroomRequests(Declaration declaration) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localClassroomRequestsKey);
    final requests = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
      .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final expectedIds = _expectedClassroomRequestIds(declaration);
    final byId = <String, Map<String, dynamic>>{
      for (final item in requests)
        if ((item['id'] ?? '').toString().isNotEmpty)
          (item['id'] ?? '').toString(): item,
    };
    if (expectedIds.any((id) => !byId.containsKey(id))) {
      throw Exception('Faltan solicitudes provisionales de esta versión. No se cambió el estado de la declaración.');
    }
    if (expectedIds.any((id) => byId[id]!['status'] != 'PENDIENTE')) {
      throw Exception('Una reserva ya cambió de estado. No se cambió el estado de la declaración.');
    }
    final now = DateTime.now().toIso8601String();
    for (final id in expectedIds) {
      final request = byId[id]!;
      request['status'] = 'LIBERADA';
      request['updatedAt'] = now;
      request['decisionObservation'] = declaration.state == 'DEVUELTA'
        ? 'Reserva temporal liberada porque la declaración fue devuelta para corrección.'
        : 'Reserva temporal liberada porque la declaración fue anulada.';
    }
    await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
  }

  /// Guarda un borrador junto con sus reservas temporales de aula.
  /// Comprueba la disponibilidad antes de confirmar las escrituras.
  /// Mantiene asociados el borrador y los bloques que ocupa.
  Future<void> _saveDraftWithClassroomReservations(Declaration declaration) async {
    if (declaration.campusId.trim().isEmpty) {
      throw Exception('Su perfil no tiene una sede asignada. No se guardó el borrador.');
    }

    final rooms = await listClassrooms(campusId: declaration.campusId, activeOnly: true);
    final proposed = <Map<String, dynamic>>[];
    for (var index = 0; index < declaration.appointments.length; index++) {
      final appointment = declaration.appointments[index];
      if (appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) {
        throw Exception('Seleccione un aula del catálogo para cada nombramiento antes de guardar.');
      }
      final roomMatches = rooms.where((room) => room['id'] == appointment.classroomId);
      if (roomMatches.isEmpty) {
        throw Exception('El aula seleccionada ya no está activa en su sede.');
      }
      final room = roomMatches.first;
      final slots = appointment.blocks.map((block) => <String, String>{
        'day': block.day,
        'startTime': block.startTime,
        'endTime': block.endTime,
      }).toList();
      _validateWeeklySlots(slots, enforceDeclarationRestrictions: true);
      final id = 'decl-${declaration.id}-v${declaration.version}-a$index';
      final now = DateTime.now().toIso8601String();
      proposed.add(<String, dynamic>{
        'requestId': id,
        'declarationId': declaration.id,
        'declarationVersion': declaration.version,
        'periodId': declaration.periodId,
        'period': declaration.period,
        'reservationType': 'DRAFT',
        'classroomId': appointment.classroomId,
        'classroomName': (room['name'] ?? 'Aula').toString(),
        'campusId': declaration.campusId,
        'campusName': (room['campusName'] ?? '').toString(),
        'ownerName': declaration.ownerName,
        'weeklyHours': slots,
        'status': 'PENDIENTE',
        'createdAt': now,
        'updatedAt': now,
      });
    }

    final declarationRef = _firestore.collection('declarations').doc(declaration.id);
    if (proposed.isEmpty) {
      // Saving a draft with no classroom frees any provisional holds from this same draft.
      final current = await _loadClassroomAvailability(campusId: declaration.campusId);
      final staleDrafts = current.where((item) =>
        item['reservationType'] == 'DRAFT' &&
        item['declarationId'] == declaration.id &&
        item['status'] == 'PENDIENTE').toList();
      if (staleDrafts.isEmpty) {
        await declarationRef.set(declaration.toMap());
        return;
      }
      // Fall through to the transactional path so old holds are released safely.
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      // First discover any previous provisional holds, including holds on an old room
      // that this edited draft no longer requests.
      final firstAvailability = await _loadClassroomAvailability(campusId: declaration.campusId);
      final firstDrafts = firstAvailability.where((item) =>
        item['reservationType'] == 'DRAFT' &&
        item['declarationId'] == declaration.id &&
        item['status'] == 'PENDIENTE').toList();
      final proposalIds = proposed.map((item) => item['requestId'].toString()).toSet();
      final roomIds = <String>{
        ...proposed.map((item) => item['classroomId'].toString()),
        ...firstDrafts.map((item) => (item['classroomId'] ?? '').toString()).where((id) => id.isNotEmpty),
      }.toList()..sort();

      if (roomIds.isEmpty) {
        await declarationRef.set(declaration.toMap());
        return;
      }

      // Capture lock revisions BEFORE the availability query. A transaction that
      // runs concurrently will change the revision and force this attempt to retry.
      final expectedVersions = <String, int>{};
      for (final roomId in roomIds) {
        final lockSnapshot = await _firestore.collection('classroomLocks').doc(roomId).get();
        expectedVersions[roomId] = (lockSnapshot.data()?['revision'] as num?)?.toInt() ?? 0;
      }

      final availability = await _loadClassroomAvailability(campusId: declaration.campusId);
      final ownRequests = await _loadOwnedClassroomRequests(
        campusId: declaration.campusId,
        ownerUid: declaration.ownerUid,
      );
      final currentDrafts = availability.where((item) =>
        item['reservationType'] == 'DRAFT' &&
        item['declarationId'] == declaration.id &&
        item['status'] == 'PENDIENTE').toList();
      final freshRoomIds = <String>{
        ...proposed.map((item) => item['classroomId'].toString()),
        ...currentDrafts.map((item) => (item['classroomId'] ?? '').toString()).where((id) => id.isNotEmpty),
      };
      if (!roomIds.toSet().containsAll(freshRoomIds)) {
        if (attempt == 2) {
          throw Exception('La disponibilidad cambió mientras se guardaba el borrador. Actualice e inténtelo de nuevo.');
        }
        continue;
      }

      final active = <Map<String, dynamic>>[
        ...availability,
        ...ownRequests,
      ].where((item) =>
        ['PENDIENTE', 'APROBADA'].contains(item['status']) &&
        !(item['reservationType'] == 'DRAFT' && item['declarationId'] == declaration.id)).toList();

      for (final proposal in proposed) {
        final roomMatches = rooms.where((room) => room['id'] == proposal['classroomId']);
        if (roomMatches.isEmpty) throw Exception('El aula seleccionada ya no está activa en su sede.');
        _checkRequestAgainstRoom(
          proposal,
          roomMatches.first,
          [...active, ...proposed.where((other) => other['requestId'] != proposal['requestId'])],
        );
      }

      final staleDrafts = currentDrafts.where((item) =>
        !proposalIds.contains((item['id'] ?? item['requestId'] ?? '').toString())).toList();
      if (proposed.isEmpty && staleDrafts.isEmpty) {
        await declarationRef.set(declaration.toMap());
        return;
      }
      final touchedRoomIds = <String>{
        ...proposed.map((item) => item['classroomId'].toString()),
        ...staleDrafts.map((item) => (item['classroomId'] ?? '').toString()).where((id) => id.isNotEmpty),
      }.toList()..sort();
      final documentIds = <String>{
        ...proposed.map((item) => item['requestId'].toString()),
        ...staleDrafts.map((item) => (item['id'] ?? item['requestId'] ?? '').toString()),
      }.where((id) => id.isNotEmpty).toList()..sort();

      try {
        await _firestore.runTransaction((transaction) async {
          // Read all lock and reservation documents before any writes.
          final lockSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final roomId in roomIds) {
            lockSnapshots[roomId] = await transaction.get(_firestore.collection('classroomLocks').doc(roomId));
          }
          for (final roomId in roomIds) {
            final latest = (lockSnapshots[roomId]!.data()?['revision'] as num?)?.toInt() ?? 0;
            if (latest != expectedVersions[roomId]) throw _ClassroomAvailabilityChanged();
          }

          final reservationSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final id in documentIds) {
            reservationSnapshots[id] = await transaction.get(_firestore.collection('classroomAvailability').doc(id));
          }

          final now = DateTime.now().toIso8601String();
          transaction.set(declarationRef, declaration.toMap());
          for (final proposal in proposed) {
            final id = proposal['requestId'].toString();
            final prior = reservationSnapshots[id];
            if (prior != null && prior.exists && prior.data()?['reservationType'] != 'DRAFT') {
              throw Exception('La reserva del aula ya existe como solicitud formal. Actualice la disponibilidad e inténtelo de nuevo.');
            }
            // Keep the original creation timestamp when editing a draft hold.
            // Firestore rules treat createdAt as immutable for existing draft holds.
            if (prior != null && prior.exists) {
              proposal['createdAt'] = prior.data()?['createdAt'] ?? proposal['createdAt'];
            }
            transaction.set(_firestore.collection('classroomAvailability').doc(id), proposal);
          }
          for (final stale in staleDrafts) {
            final id = (stale['id'] ?? stale['requestId'] ?? '').toString();
            final prior = reservationSnapshots[id];
            if (prior != null && prior.exists && prior.data()?['reservationType'] == 'DRAFT') {
              transaction.update(_firestore.collection('classroomAvailability').doc(id), {
                'status': 'LIBERADA',
                'updatedAt': now,
              });
            }
          }
          for (final roomId in touchedRoomIds) {
            final proposalForRoom = proposed.where((item) => item['classroomId'] == roomId).toList();
            final staleForRoom = staleDrafts.where((item) => item['classroomId'] == roomId).toList();
            final lastReservation = proposalForRoom.isNotEmpty
                ? proposalForRoom.first['requestId'].toString()
                : (staleForRoom.first['id'] ?? staleForRoom.first['requestId']).toString();
            transaction.set(_firestore.collection('classroomLocks').doc(roomId), <String, dynamic>{
              'campusId': declaration.campusId,
              'classroomId': roomId,
              'revision': expectedVersions[roomId]! + 1,
              'lastRequestId': lastReservation,
              'updatedAt': now,
            });
          }
        });
        return;
      } on _ClassroomAvailabilityChanged {
        if (attempt == 2) {
          throw Exception('La disponibilidad del aula cambió mientras se guardaba el borrador. Revise el horario e inténtelo de nuevo.');
        }
      }
    }
  }

  /// Actualiza las reservas de un borrador en almacenamiento local.
  /// Reemplaza los bloques previos por los que contiene el borrador actual.
  /// Mantiene la agenda de demostración sincronizada con la declaración.
  Future<void> _saveLocalDraftReservations(Declaration declaration) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localClassroomRequestsKey);
    final all = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final ownDrafts = all.where((item) => item['draftReservation'] == true && item['declarationId'] == declaration.id).toList();
    final proposalIds = <String>{};
    final rooms = await listClassrooms(campusId: declaration.campusId, activeOnly: true);
    final proposals = <Map<String, dynamic>>[];
    for (var index = 0; index < declaration.appointments.length; index++) {
      final appointment = declaration.appointments[index];
      if (appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) throw Exception('Seleccione un aula del catálogo para cada nombramiento antes de guardar.');
      final matches = rooms.where((room) => room['id'] == appointment.classroomId);
      if (matches.isEmpty) throw Exception('El aula seleccionada ya no está activa en su sede.');
      final id = 'decl-${declaration.id}-v${declaration.version}-a$index';
      final slots = appointment.blocks.map((block) => <String, String>{'day': block.day, 'startTime': block.startTime, 'endTime': block.endTime}).toList();
      _validateWeeklySlots(slots, enforceDeclarationRestrictions: true);
      proposals.add(<String, dynamic>{
        'id': id, 'requestId': id, 'declarationId': declaration.id,
        'declarationVersion': declaration.version,
        'periodId': declaration.periodId, 'period': declaration.period,
        'draftReservation': true,
        'classroomId': appointment.classroomId, 'classroomName': (matches.first['name'] ?? 'Aula').toString(),
        'campusId': declaration.campusId, 'campusName': (matches.first['campusName'] ?? '').toString(),
        'ownerUid': declaration.ownerUid, 'ownerName': declaration.ownerName, 'supervisorUid': declaration.supervisorUid,
        'weeklyHours': slots, 'status': 'PENDIENTE',
        'createdAt': DateTime.now().toIso8601String(), 'updatedAt': DateTime.now().toIso8601String(),
      });
      proposalIds.add(id);
    }
    final defaultPeriod = await getActivePeriod();
    final defaultPeriodId = (defaultPeriod['id'] ?? defaultPeriod['periodId'] ?? '').toString();
    final defaultPeriodName = (defaultPeriod['name'] ?? '').toString();
    final active = all.where((item) =>
      ['PENDIENTE', 'APROBADA'].contains(item['status']) &&
      !(item['draftReservation'] == true && item['declarationId'] == declaration.id)).map((item) => <String, dynamic>{
        ...item,
        if ((item['periodId'] ?? '').toString().isEmpty) 'periodId': ((item['period'] ?? item['periodName'] ?? '').toString().isNotEmpty ? _periodId((item['period'] ?? item['periodName']).toString()) : defaultPeriodId),
        if ((item['period'] ?? item['periodName'] ?? '').toString().isEmpty && defaultPeriodName.isNotEmpty) 'period': defaultPeriodName,
      }).toList();
    for (final proposal in proposals) {
      final room = rooms.firstWhere((item) => item['id'] == proposal['classroomId']);
      _checkRequestAgainstRoom(proposal, room, [...active, ...proposals.where((item) => item['id'] != proposal['id'])]);
    }
    all.removeWhere((item) => item['draftReservation'] == true && item['declarationId'] == declaration.id);
    all.removeWhere((item) => proposalIds.contains(item['id']));
    all.addAll(proposals);
    // Old draft holds that are no longer present are released, not deleted from history.
    for (final old in ownDrafts.where((item) => !proposalIds.contains(item['id']))) {
      old['status'] = 'LIBERADA';
      old['updatedAt'] = DateTime.now().toIso8601String();
      all.add(old);
    }
    await prefs.setString(_localClassroomRequestsKey, jsonEncode(all));
  }

  /// Guarda el envío de la declaración y sus solicitudes de aula en una operación atómica.
  /// Comprueba las condiciones antes de confirmar las escrituras relacionadas.
  /// Evita guardar el envío sin actualizar las reservas correspondientes.
  Future<void> _saveSubmissionAtomically(Declaration declaration) async {
    if (declaration.campusId.trim().isEmpty) {
      throw Exception('Su perfil no tiene una sede válida. No se envió la declaración.');
    }

    final rooms = await listClassrooms(campusId: declaration.campusId, activeOnly: true);
    final proposals = <Map<String, dynamic>>[];

    for (var index = 0; index < declaration.appointments.length; index++) {
      final appointment = declaration.appointments[index];
      if (appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) {
        throw Exception('Seleccione un aula del catálogo para cada nombramiento antes de enviar al superior.');
      }
      final roomMatches = rooms.where((room) => room['id'] == appointment.classroomId);
      if (roomMatches.isEmpty) {
        throw Exception('El aula seleccionada ya no está activa en su sede.');
      }
      final room = roomMatches.first;
      final slots = appointment.blocks.map((block) => <String, String>{
        'day': block.day,
        'startTime': block.startTime,
        'endTime': block.endTime,
      }).toList();
      _validateWeeklySlots(slots, enforceDeclarationRestrictions: true);
      proposals.add(<String, dynamic>{
        'id': 'decl-${declaration.id}-v${declaration.version}-a$index',
        'declarationId': declaration.id,
        'declarationVersion': declaration.version,
        'periodId': declaration.periodId,
        'period': declaration.period,
        'classroomId': appointment.classroomId,
        'classroomName': (room['name'] ?? 'Aula').toString(),
        'campusId': declaration.campusId,
        'campusName': (room['campusName'] ?? '').toString(),
        'ownerUid': declaration.ownerUid,
        'ownerName': declaration.ownerName,
        'supervisorUid': declaration.supervisorUid,
        'weeklyHours': slots,
        'status': 'PENDIENTE',
        'createdAt': DateTime.now().toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'decisionBy': '',
        'decisionAt': '',
        'decisionObservation': '',
      });
    }

    // Si la declaración no solicita aulas, no necesita consultar el índice de disponibilidad.
    if (proposals.isEmpty) {
      await _firestore.collection('declarations').doc(declaration.id).set(declaration.toMap());
      return;
    }

    final roomIds = proposals.map((item) => item['classroomId'].toString()).toSet().toList();
    for (var attempt = 0; attempt < 3; attempt++) {
      // Se captura la revisión antes de consultar solicitudes. Si otra operación
      // reserva el aula durante la consulta, la transacción detectará el cambio.
      final expectedVersions = <String, int>{};
      for (final roomId in roomIds) {
        final lock = await _firestore.collection('classroomLocks').doc(roomId).get();
        expectedVersions[roomId] = (lock.data()?['revision'] as num?)?.toInt() ?? 0;
      }

      final availability = await _loadClassroomAvailability(campusId: declaration.campusId);
      final ownRequests = await _loadOwnedClassroomRequests(
        campusId: declaration.campusId,
        ownerUid: declaration.ownerUid,
      );
      final existingRequests = [...availability, ...ownRequests];
      final activeRequests = existingRequests.where((request) =>
        ['PENDIENTE', 'APROBADA'].contains(request['status']) &&
        !(request['reservationType'] == 'DRAFT' && request['declarationId'] == declaration.id)).toList();

      for (final proposed in proposals) {
        // Only an actual private request document counts as already submitted.
        // A draft hold in classroomAvailability must still be checked and converted.
        final existingSameId = ownRequests.any((item) =>
          (item['id'] ?? item['requestId'] ?? '').toString() == proposed['id'].toString());
        if (existingSameId) continue;
        final room = rooms.firstWhere((item) => item['id'] == proposed['classroomId']);
        _checkRequestAgainstRoom(
          proposed,
          room,
          [...activeRequests, ...proposals.where((item) => item['id'] != proposed['id'])],
        );
      }

      // Only a real classroomRequests document means this request was already submitted.
      // A draft-only availability projection must be converted into a formal request.
      final ownRequestIds = ownRequests.map((item) => (item['id'] ?? item['requestId'] ?? '').toString()).toSet();
      final newRequests = proposals.where((proposed) =>
        !ownRequestIds.contains(proposed['id'].toString())
      ).toList();

      try {
        await _firestore.runTransaction((transaction) async {
          final lockSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final roomId in roomIds) {
            lockSnapshots[roomId] = await transaction.get(
              _firestore.collection('classroomLocks').doc(roomId),
            );
          }

          for (final roomId in roomIds) {
            final currentVersion = (lockSnapshots[roomId]!.data()?['revision'] as num?)?.toInt() ?? 0;
            if (currentVersion != expectedVersions[roomId]) {
              throw _ClassroomAvailabilityChanged();
            }
          }

          final now = DateTime.now().toIso8601String();
          for (final roomId in roomIds) {
            final relatedNewRequests = newRequests.where((item) => item['classroomId'] == roomId).toList();
            // Si ya existiera una solicitud idéntica, no se necesita aumentar el
            // contador de esta aula. En una transición nueva normalmente habrá una.
            if (relatedNewRequests.isEmpty) continue;
            final selectedRequest = relatedNewRequests.first;
            transaction.set(
              _firestore.collection('classroomLocks').doc(roomId),
              <String, dynamic>{
                'campusId': declaration.campusId,
                'classroomId': roomId,
                'revision': expectedVersions[roomId]! + 1,
                'lastRequestId': selectedRequest['id'],
                'updatedAt': now,
              },
            );
          }

          transaction.set(
            _firestore.collection('declarations').doc(declaration.id),
            declaration.toMap(),
          );
          for (final request in newRequests) {
            final requestId = request['id'].toString();
            transaction.set(
              _firestore.collection('classroomRequests').doc(requestId),
              request,
            );
            transaction.set(
              _firestore.collection('classroomAvailability').doc(requestId),
              _availabilityRecord(request),
            );
          }
        });
        return;
      } on _ClassroomAvailabilityChanged {
        if (attempt == 2) {
          throw Exception('La disponibilidad del aula cambió mientras se enviaba la declaración. Revise el horario e inténtelo de nuevo.');
        }
        // Vuelve a consultar las solicitudes antes de intentar reservar de nuevo.
      }
    }
  }

  /// Sincroniza las solicitudes de aula con una declaración.
  /// Compara el estado y los bloques actuales con las reservas registradas.
  /// Actualiza las solicitudes que deben mantenerse, aprobarse o liberarse.
  Future<void> _syncClassroomRequestsForDeclaration(Declaration declaration) async {
    final proposed = <Map<String, dynamic>>[];
    final rooms = await listClassrooms(
      campusId: declaration.campusId,
      activeOnly: true,
    );

    // Primero valida todas las solicitudes para evitar guardar solo una parte.
    for (var index = 0; index < declaration.appointments.length; index++) {
      final appointment = declaration.appointments[index];
      if (appointment.blocks.isEmpty) continue;
      if (appointment.classroomId.trim().isEmpty) {
        throw Exception('Seleccione un aula del catálogo para cada nombramiento antes de enviar al superior.');
      }

      final matches = rooms.where((room) => room['id'] == appointment.classroomId);
      if (matches.isEmpty) {
        throw Exception('El aula seleccionada ya no está activa en su sede.');
      }

      final room = matches.first;
      final slots = appointment.blocks.map((block) => <String, String>{
        'day': block.day,
        'startTime': block.startTime,
        'endTime': block.endTime,
      }).toList();
      _validateWeeklySlots(slots, enforceDeclarationRestrictions: true);

      proposed.add(<String, dynamic>{
        'id': 'decl-${declaration.id}-v${declaration.version}-a$index',
        'declarationId': declaration.id,
        'declarationVersion': declaration.version,
        'periodId': declaration.periodId,
        'period': declaration.period,
        'classroomId': appointment.classroomId,
        'classroomName': (room['name'] ?? 'Aula').toString(),
        'campusId': declaration.campusId,
        'campusName': (room['campusName'] ?? '').toString(),
        'ownerUid': declaration.ownerUid,
        'ownerName': declaration.ownerName,
        'supervisorUid': declaration.supervisorUid,
        'weeklyHours': slots,
        'status': 'PENDIENTE',
        'createdAt': DateTime.now().toIso8601String(),
        'updatedAt': DateTime.now().toIso8601String(),
        'decisionBy': '',
        'decisionAt': '',
        'decisionObservation': '',
      });
    }

    if (proposed.isEmpty) return;

    final existingRequestsRaw = await _loadAllClassroomRequests(campusId: declaration.campusId);
    final currentPeriod = await getActivePeriod();
    final fallbackPeriodId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
    final fallbackPeriodName = (currentPeriod['name'] ?? '').toString();
    final existingRequests = existingRequestsRaw.map((request) => <String, dynamic>{
      ...request,
      if ((request['periodId'] ?? '').toString().isEmpty) 'periodId': ((request['period'] ?? request['periodName'] ?? '').toString().isNotEmpty ? _periodId((request['period'] ?? request['periodName']).toString()) : fallbackPeriodId),
      if ((request['period'] ?? request['periodName'] ?? '').toString().isEmpty && fallbackPeriodName.isNotEmpty) 'period': fallbackPeriodName,
    }).toList();
    final activeRequests = existingRequests.where((request) =>
        request['status'] == 'PENDIENTE' ||
        request['status'] == 'APROBADA').toList();

    // Revisa solicitudes pendientes Y aprobadas antes de guardar cualquiera.
    for (final request in proposed) {
      final existingSameId = existingRequests.where(
        (item) => item['id'] == request['id'] && item['draftReservation'] != true,
      );
      if (existingSameId.isNotEmpty) {
        // No sobrescribe solicitudes ya creadas: Firestore rules no permiten
        // reiniciar una solicitud pendiente/rechazada mediante un set().
        continue;
      }
      _checkRequestAgainstRoom(request, <String, dynamic>{
        'id': request['classroomId'],
        'campusId': request['campusId'],
        'active': true,
        'weeklyHours': _fixedClassroomHours,
      }, [...activeRequests, ...proposed.where((item) => item['id'] != request['id'])]);
    }

    final newRequests = proposed.where((request) =>
        !existingRequests.any((item) => item['id'] == request['id'] && item['draftReservation'] != true)).toList();
    if (newRequests.isEmpty) return;

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      final requests = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
      final newIds = newRequests.map((item) => item['id']).toSet();
      requests.removeWhere((item) => newIds.contains(item['id']) && item['draftReservation'] == true);
      requests.addAll(newRequests);
      await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
      return;
    }

    // Las reglas exigen que la declaración ya esté en PENDIENTE_FIRMA_SUPERIOR.
    // Se usa un batch para escribir todas las nuevas solicitudes juntas.
    final batch = _firestore.batch();
    for (final request in newRequests) {
      final id = request['id'].toString();
      batch.set(_firestore.collection('classroomRequests').doc(id), request);
    }
    await batch.commit();
  }

  /// Consulta el índice de disponibilidad de las aulas.
  /// Aplica los filtros de sede, período y permisos cuando corresponden.
  /// Devuelve los bloques mínimos que utiliza la agenda.
  Future<List<Map<String, dynamic>>> listClassroomAvailability({
    required String campusId,
    required String classroomId,
  }) async {
    if (!useFirebase) {
      final requests = await _loadAllClassroomRequests(campusId: campusId);
      final currentPeriod = await getActivePeriod();
      final legacyPeriodId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
      final legacyPeriodName = (currentPeriod['name'] ?? '').toString();
      return requests.where((request) => request['classroomId'] == classroomId)
          .map((request) {
            final record = <String, dynamic>{'id': request['id'], ..._availabilityRecord(request)};
            if ((record['periodId'] ?? '').toString().isEmpty) {
              final storedPeriodName = (record['period'] ?? record['periodName'] ?? '').toString();
              record['periodId'] = storedPeriodName.isNotEmpty ? _periodId(storedPeriodName) : legacyPeriodId;
            }
            if ((record['period'] ?? '').toString().isEmpty) record['period'] = legacyPeriodName;
            return record;
          }).toList();
    }
    final indexState = await _firestore.collection('classroomAvailabilityMeta').doc('current').get();
    if (!indexState.exists || indexState.data()?['ready'] != true ||
        (indexState.data()?['schemaVersion'] as num?)?.toInt() != 4) {
      throw Exception('La agenda requiere una sincronización inicial. Entre como administrador, abra Aulas y espere a que finalice la sincronización.');
    }
    final snapshot = await _firestore.collection('classroomAvailability')
        .where('campusId', isEqualTo: campusId.trim()).get();
    final currentPeriod = await getActivePeriod();
    final legacyPeriodId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
    final legacyPeriodName = (currentPeriod['name'] ?? '').toString();
    return snapshot.docs
        .where((doc) => doc.data()['classroomId'] == classroomId.trim())
        .map((doc) {
          final data = doc.data();
          return <String, dynamic>{
            'id': doc.id,
            ...data,
            if ((data['periodId'] ?? '').toString().isEmpty) 'periodId': ((data['period'] ?? data['periodName'] ?? '').toString().isNotEmpty ? _periodId((data['period'] ?? data['periodName']).toString()) : legacyPeriodId),
            if ((data['period'] ?? '').toString().isEmpty && legacyPeriodName.isNotEmpty) 'period': legacyPeriodName,
          };
        })
        .toList();
  }

  /// Convierte una solicitud en un registro mínimo de disponibilidad.
  /// Selecciona únicamente los datos necesarios para mostrar la reserva.
  /// Devuelve la proyección utilizada por la agenda compartida.
  Map<String, dynamic> _availabilityRecord(Map<String, dynamic> request) => <String, dynamic>{
    'requestId': (request['id'] ?? request['requestId'] ?? '').toString(),
    'declarationId': (request['declarationId'] ?? '').toString(),
    'declarationVersion': (request['declarationVersion'] as num?)?.toInt() ?? 1,
    'periodId': (request['periodId'] ?? '').toString(),
    'period': (request['period'] ?? request['periodName'] ?? '').toString(),
    'reservationType': (request['reservationType'] ?? (request['draftReservation'] == true ? 'DRAFT' : 'REQUEST')).toString(),
    'classroomId': (request['classroomId'] ?? '').toString(),
    'classroomName': (request['classroomName'] ?? 'Aula').toString(),
    'campusId': (request['campusId'] ?? '').toString(),
    'campusName': (request['campusName'] ?? '').toString(),
    // Nombre visible únicamente como dato mínimo de identificación de la reserva dentro de la sede.
    'ownerName': (request['ownerName'] ?? '').toString(),
    'weeklyHours': ((request['weeklyHours'] as List?) ?? const [])
        .whereType<Map>()
        .map((slot) => Map<String, String>.from(
          slot.map((key, value) => MapEntry(key.toString(), value.toString())),
        )).toList(),
    'status': (request['status'] ?? 'PENDIENTE').toString(),
    'createdAt': (request['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
    'updatedAt': (request['updatedAt'] ?? DateTime.now().toIso8601String()).toString(),
  };

  /// Carga los registros mínimos de disponibilidad de las aulas.
  /// Consulta la proyección por sede sin exponer datos personales completos.
  /// Devuelve la información necesaria para detectar bloques ocupados.
  Future<List<Map<String, dynamic>>> _loadClassroomAvailability({required String campusId}) async {
    if (campusId.trim().isEmpty) {
      throw Exception('No se puede consultar disponibilidad sin una sede válida.');
    }
    if (!useFirebase) {
      final requests = await _loadAllClassroomRequests(campusId: campusId);
      return requests.map((request) => <String, dynamic>{
        'id': request['id'], ..._availabilityRecord(request),
      }).toList();
    }
    try {
      final indexState = await _firestore.collection('classroomAvailabilityMeta').doc('current').get();
      if (!indexState.exists || indexState.data()?['ready'] != true ||
          (indexState.data()?['schemaVersion'] as num?)?.toInt() != 4) {
        throw Exception('La disponibilidad requiere una sincronización inicial. Entre como administrador y abra Aulas; espere a que termine y vuelva a intentarlo.');
      }
      final snapshot = await _firestore.collection('classroomAvailability')
          .where('campusId', isEqualTo: campusId.trim()).get();
      final currentPeriod = await getActivePeriod();
      final legacyPeriodId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
      final legacyPeriodName = (currentPeriod['name'] ?? '').toString();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return <String, dynamic>{
          'id': doc.id,
          ...data,
          if ((data['periodId'] ?? '').toString().isEmpty) 'periodId': ((data['period'] ?? data['periodName'] ?? '').toString().isNotEmpty ? _periodId((data['period'] ?? data['periodName']).toString()) : legacyPeriodId),
          if ((data['period'] ?? '').toString().isEmpty && legacyPeriodName.isNotEmpty) 'period': legacyPeriodName,
        };
      }).toList();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception('Firestore no permite leer el índice privado de disponibilidad. Verifique que publicó las reglas y que su perfil esté activo con el campusId correcto.');
      }
      rethrow;
    }
  }

  /// Carga las solicitudes completas que pertenecen al usuario autenticado.
  /// Filtra los registros por propietario y sede.
  /// Permite validar los propios borradores y reservas.
  Future<List<Map<String, dynamic>>> _loadOwnedClassroomRequests({
    required String campusId,
    required String ownerUid,
  }) async {
    if (ownerUid.trim().isEmpty) return <Map<String, dynamic>>[];
    if (!useFirebase) {
      final requests = await _loadAllClassroomRequests(campusId: campusId);
      return requests.where((item) => item['ownerUid'] == ownerUid).toList();
    }
    final snapshot = await _firestore.collection('classroomRequests')
        .where('campusId', isEqualTo: campusId.trim())
        .where('ownerUid', isEqualTo: ownerUid.trim()).get();
    return snapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
  }

  /// Reconstruye el índice de disponibilidad a partir de las solicitudes.
  /// Convierte los datos autorizados a la estructura mínima de agenda.
  /// Actualiza la proyección que se consulta para detectar conflictos.
  Future<void> _syncClassroomAvailabilityFromRequests(List<Map<String, dynamic>> requests) async {
    final metaReference = _firestore.collection('classroomAvailabilityMeta').doc('current');
    // Fail closed while a rebuild runs so declarations cannot rely on a partial index.
    await metaReference.set({
      'ready': false,
      'schemaVersion': 4,
      'updatedAt': DateTime.now().toIso8601String(),
    });
    final defaultPeriod = await getActivePeriod();
    final defaultPeriodId = (defaultPeriod['id'] ?? defaultPeriod['periodId'] ?? '').toString();
    final defaultPeriodName = (defaultPeriod['name'] ?? '').toString();
    final registeredPeriods = await listPeriods();
    final activeAndHistorical = <Map<String, dynamic>>[];
    for (final request in requests.where((item) => (item['id'] ?? item['requestId'] ?? '').toString().isNotEmpty)) {
      if ((request['periodId'] ?? '').toString().isNotEmpty && (request['period'] ?? '').toString().isNotEmpty) {
        activeAndHistorical.add(request);
        continue;
      }
      var periodName = (request['period'] ?? request['periodName'] ?? '').toString();
      var periodId = (request['periodId'] ?? '').toString();
      final declarationId = (request['declarationId'] ?? '').toString();
      if (declarationId.isNotEmpty && (periodName.isEmpty || periodId.isEmpty)) {
        final declarationSnapshot = await _firestore.collection('declarations').doc(declarationId).get();
        final declarationData = declarationSnapshot.data() ?? <String, dynamic>{};
        if (periodName.isEmpty) periodName = (declarationData['period'] ?? '').toString();
        if (periodId.isEmpty) periodId = (declarationData['periodId'] ?? '').toString();
      }
      if (periodId.isEmpty && periodName.isNotEmpty) {
        final matchingPeriods = registeredPeriods.where((item) => (item['name'] ?? '').toString() == periodName).toList();
        if (matchingPeriods.isNotEmpty) {
          periodId = (matchingPeriods.first['id'] ?? matchingPeriods.first['periodId'] ?? '').toString();
        }
      }
      if (periodId.isEmpty) periodId = defaultPeriodId;
      if (periodName.isEmpty) periodName = defaultPeriodName;
      activeAndHistorical.add(<String, dynamic>{
        ...request,
        if (periodId.isNotEmpty) 'periodId': periodId,
        if (periodName.isNotEmpty) 'period': periodName,
      });
    }

    // Los lotes pequeños evitan acercarse al límite de operaciones de Firestore.
    for (var start = 0; start < activeAndHistorical.length; start += 10) {
      final end = (start + 10 < activeAndHistorical.length) ? start + 10 : activeAndHistorical.length;
      final batch = _firestore.batch();
      for (final request in activeAndHistorical.sublist(start, end)) {
        final id = (request['id'] ?? request['requestId'] ?? '').toString();
        final reference = _firestore.collection('classroomAvailability').doc(id);
        batch.set(reference, _availabilityRecord({...request, 'id': id}));
      }
      if (end > start) await batch.commit();
    }

    // Repara los campos mínimos del borrador, vinculándolos a su declaración y período.
    final draftSnapshot = await _firestore.collection('classroomAvailability')
        .where('reservationType', isEqualTo: 'DRAFT').get();
    for (var start = 0; start < draftSnapshot.docs.length; start += 10) {
      final end = (start + 10 < draftSnapshot.docs.length)
          ? start + 10
          : draftSnapshot.docs.length;
      final batch = _firestore.batch();
      var hasUpdates = false;
      for (final draft in draftSnapshot.docs.sublist(start, end)) {
        final draftData = draft.data();
        final declarationId = (draftData['declarationId'] ?? '').toString();
        if (declarationId.isEmpty) continue;
        final declarationSnapshot = await _firestore.collection('declarations').doc(declarationId).get();
        if (!declarationSnapshot.exists) continue;
        final declarationData = declarationSnapshot.data() ?? <String, dynamic>{};
        final ownerName = (declarationData['ownerName'] ?? '').toString().trim();
        final periodName = (declarationData['period'] ?? '').toString().trim();
        var periodId = (declarationData['periodId'] ?? '').toString().trim();
        if (periodName.isEmpty) continue;
        if (periodId.isEmpty) {
          final matchingPeriods = registeredPeriods.where((item) => (item['name'] ?? '').toString() == periodName).toList();
          if (matchingPeriods.isNotEmpty) {
            periodId = (matchingPeriods.first['id'] ?? matchingPeriods.first['periodId'] ?? '').toString();
          }
        }
        if (periodId.isEmpty) continue;
        final needsUpdate = (draftData['ownerName'] ?? '').toString().trim() != ownerName
            || (draftData['periodId'] ?? '').toString() != periodId
            || (draftData['period'] ?? '').toString() != periodName;
        if (!needsUpdate) continue;
        batch.update(draft.reference, {
          'ownerName': ownerName,
          'periodId': periodId,
          'period': periodName,
          'updatedAt': DateTime.now().toIso8601String(),
        });
        hasUpdates = true;
      }
      if (hasUpdates) await batch.commit();
    }

    await metaReference.set({
      'ready': true,
      'schemaVersion': 4,
      'updatedAt': DateTime.now().toIso8601String(),
      'requestCount': activeAndHistorical.length,
    });
  }

  /// Carga las solicitudes necesarias para una operación administrativa autorizada.
  /// Comprueba el alcance permitido para consultar los registros.
  /// Devuelve la información que se necesita para sincronizar disponibilidad.
  Future<List<Map<String, dynamic>>> _loadAllClassroomRequests({String? campusId}) async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      if (raw == null) return <Map<String, dynamic>>[];
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (campusId == null || campusId.trim().isEmpty) {
      throw Exception('No se puede comprobar la disponibilidad porque falta la sede del perfil.');
    }
    Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests')
        .where('campusId', isEqualTo: campusId.trim());
    try {
      final snapshot = await query.get();
      return snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception(
          'No se pudo comprobar la disponibilidad de aulas por permisos de Firestore. '
          'No se guardó el borrador. Verifique que las reglas publicadas permitan consultar classroomRequests de la misma sede.',
        );
      }
      rethrow;
    }
  }

  /// Sube el PDF final al almacenamiento configurado.
  /// Comprueba los datos necesarios antes de iniciar la carga.
  /// Devuelve la dirección del archivo cuando la operación concluye.
  Future<String?> uploadFinalPdf(String declarationId, Uint8List bytes) async {
    if (!useFirebase) return null;
    final reference = _storage.ref('pdf/$declarationId/final.pdf');
    await reference.putData(
      bytes,
      SettableMetadata(contentType: 'application/pdf'),
    );
    return reference.getDownloadURL();
  }

  /// Lee las declaraciones guardadas en el almacenamiento local.
  /// Convierte los datos persistidos en modelos de declaración.
  /// Devuelve la lista utilizada en el modo de demostración.
  Future<List<Declaration>> _readLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localKey);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map>()
          .map((item) => Declaration.fromMap(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return [];
    }
  }
}

/// Representa un cambio detectado en la disponibilidad de aulas.
/// Transporta la información necesaria para actualizar la agenda.
/// Permite reaccionar a cambios sin exponer datos personales innecesarios.
class _ClassroomAvailabilityChanged implements Exception {
  /// Crea una instancia de _ClassroomAvailabilityChanged.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ClassroomAvailabilityChanged();
}
