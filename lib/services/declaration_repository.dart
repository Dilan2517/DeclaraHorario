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

/// Guarda y consulta declaraciones en almacenamiento local o Firebase.
class DeclarationRepository {
  DeclarationRepository({required this.useFirebase});

  final bool useFirebase;
  static const String _localKey = 'declarahorario.declarations.v1';
  static const String _localPeriodKey = 'declarahorario.period.name';
  static const String _localPeriodEnabledKey = 'declarahorario.period.enabled';
  static const String _localPeriodsKey = 'declarahorario.periods.v1';
  static const String _localUnitsKey = 'declarahorario.units.v1';
  static const String _localClassroomsKey = 'declarahorario.classrooms.v1';
  static const String _localClassroomRequestsKey = 'declarahorario.classroomRequests.v1';
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseStorage get _storage => FirebaseStorage.instance;


  /// Devuelve el período activo y su estado de apertura.
  Future<Map<String, dynamic>> getActivePeriod() async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      return {
        'name': prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod,
        'active': prefs.getBool(_localPeriodEnabledKey) ?? true,
      };
    }
    final snapshot = await _firestore.collection('periods').doc('current').get();
    if (!snapshot.exists || snapshot.data() == null) {
      return {'name': AppConfig.demoPeriod, 'active': false};
    }
    final data = snapshot.data()!;
    return {
      'name': (data['name'] ?? AppConfig.demoPeriod).toString(),
      'active': data['active'] == true,
    };
  }

  /// Guarda el nombre del período y habilita o bloquea la recepción de nuevos trámites.
  Future<void> saveActivePeriod(String name, bool enabled) async {
    final cleanName = name.trim();
    final periodId = cleanName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
    final updatedAt = DateTime.now().toIso8601String();
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPeriodsKey);
      final periods = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final index = periods.indexWhere((item) => item['id'] == periodId);
      final value = <String, dynamic>{'id': periodId, 'name': cleanName, 'active': enabled, 'updatedAt': updatedAt};
      if (index < 0) { periods.add(value); } else { periods[index] = value; }
      for (final item in periods) { if (item['id'] != periodId) item['active'] = false; }
      await prefs.setString(_localPeriodsKey, jsonEncode(periods));
      await prefs.setString(_localPeriodKey, cleanName);
      await prefs.setBool(_localPeriodEnabledKey, enabled);
      return;
    }
    final periods = _firestore.collection('periods');
    await periods.doc(periodId).set({'name': cleanName, 'active': enabled, 'updatedAt': updatedAt});
    final otherPeriods = await periods.get();
    final batch = _firestore.batch();
    var hasUpdates = false;
    for (final doc in otherPeriods.docs) {
      if (doc.id != periodId && doc.id != 'current' && doc.data()['active'] == true) {
        batch.update(doc.reference, {'active': false, 'updatedAt': updatedAt});
        hasUpdates = true;
      }
    }
    if (hasUpdates) await batch.commit();
    await periods.doc('current').set({
      'periodId': periodId,
      'name': cleanName,
      'active': enabled,
      'updatedAt': updatedAt,
    });
  }

  /// Lista los períodos configurados para que administración pueda consultarlos.
  Future<List<Map<String, dynamic>>> listPeriods() async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localPeriodsKey);
      if (raw == null) {
        return <Map<String, dynamic>>[{'id': 'current', 'name': prefs.getString(_localPeriodKey) ?? AppConfig.demoPeriod, 'active': prefs.getBool(_localPeriodEnabledKey) ?? true}];
      }
      return (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
        ..sort((a, b) => (b['updatedAt'] ?? '').toString().compareTo((a['updatedAt'] ?? '').toString()));
    }
    final snapshot = await _firestore.collection('periods').get();
    final result = snapshot.docs.where((doc) => doc.id != 'current').map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
    result.sort((a, b) => (b['updatedAt'] ?? '').toString().compareTo((a['updatedAt'] ?? '').toString()));
    return result;
  }

  /// Lista unidades académicas y administrativas, sin mezclar las sedes.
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

  /// Elimina duplicados que solo cambian por mayúsculas, tildes o espacios.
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

  /// Normaliza el nombre para comparar unidades sin diferenciar tildes.
  String _unitKey(String value) => value.trim().toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ü', 'u')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Genera un identificador estable para guardar la unidad en Firestore.
  String _unitId(String value) => _unitKey(value)
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  /// Identifica una sede para no registrarla por error como unidad académica.
  bool _isCampusName(String value) {
    final normalized = value.trim().toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalized == 'sede del sur' || normalized == 'sede del pacifico';
  }

  /// Devuelve las aulas registradas, filtradas por sede cuando se indica.
  /// Las aulas inactivas solo aparecen cuando activeOnly es falso.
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

  /// Guarda un aula y su disponibilidad semanal en el catálogo.
  /// No borra aulas que ya aparecen en declaraciones; permite desactivarlas.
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
    if (weeklyHours.isEmpty) throw Exception('Registre al menos un horario semanal disponible.');
    _validateWeeklySlots(weeklyHours);

    final others = await listClassrooms(campusId: campusId, activeOnly: false);
    if (others.any((room) => (room['id'] ?? '').toString() != id &&
        (room['name'] ?? '').toString().trim().toLowerCase() == cleanName.toLowerCase())) {
      throw Exception('Ya existe un aula con ese nombre en la sede seleccionada.');
    }

    final roomId = id.trim().isEmpty ? 'aula-${DateTime.now().microsecondsSinceEpoch}' : id.trim();
    if (id.trim().isNotEmpty) {
      await _ensureApprovedRequestsFit(roomId, campusId, weeklyHours);
    }
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'id': roomId,
      'name': cleanName,
      'campusId': campusId,
      'campusName': campusNames[campusId],
      'building': building.trim(),
      'capacity': capacity,
      'weeklyHours': weeklyHours.map((slot) => Map<String, String>.from(slot)).toList(),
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

  /// Impide cambiar la sede o la disponibilidad de un aula si afecta horas aprobadas.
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

  /// Lista las solicitudes de uso de aulas propias o todas las solicitudes para administración.
  Future<List<Map<String, dynamic>>> listClassroomRequests(AppUser user) async {
    List<Map<String, dynamic>> requests;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      requests = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests');
      if (user.role != UserRole.admin) {
        // Consultar por el UID evita requerir un índice compuesto para dos filtros de igualdad.
        query = query.where('ownerUid', isEqualTo: user.uid);
      }
      final snapshot = await query.get();
      requests = snapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
    }
    requests = requests.where((request) {
      if (user.role != UserRole.admin && request['ownerUid'] != user.uid) return false;
      if (user.role != UserRole.admin && request['campusId'] != user.campusId) return false;
      return true;
    }).toList();
    requests.sort((a, b) => (b['createdAt'] ?? '').toString().compareTo((a['createdAt'] ?? '').toString()));
    return requests;
  }

  /// Crea una solicitud semanal pendiente de aprobación del administrador.
  /// Mientras está pendiente no ocupa los bloques del aula.
  Future<void> createClassroomRequest({
    required AppUser user,
    required String classroomId,
    required List<Map<String, String>> weeklyHours,
    String observation = '',
  }) async {
    if (user.role != UserRole.declarant) throw Exception('Solo el profesor puede solicitar el uso de un aula.');
    if (classroomId.trim().isEmpty) throw Exception('Seleccione un aula.');
    if (weeklyHours.isEmpty) throw Exception('Agregue al menos un bloque semanal.');
    _validateWeeklySlots(weeklyHours, enforceDeclarationRestrictions: true);
    final rooms = await listClassrooms(campusId: user.campusId, activeOnly: true);
    final roomMatches = rooms.where((item) => item['id'] == classroomId);
    final room = roomMatches.isEmpty ? null : roomMatches.first;
    if (room == null) throw Exception('El aula seleccionada no está activa en su sede.');
    final now = DateTime.now().toIso8601String();
    final id = 'solicitud-aula-${DateTime.now().microsecondsSinceEpoch}';
    final data = <String, dynamic>{
      'id': id,
      'classroomId': classroomId,
      'classroomName': (room['name'] ?? '').toString(),
      'campusId': user.campusId,
      'campusName': user.campusName,
      'ownerUid': user.uid,
      'ownerName': user.name,
      'weeklyHours': weeklyHours.map((slot) => Map<String, String>.from(slot)).toList(),
      'observation': observation.trim(),
      'status': 'PENDIENTE',
      'createdAt': now,
      'updatedAt': now,
      'decisionBy': '',
      'decisionByName': '',
      'decisionAt': '',
      'decisionObservation': '',
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomRequestsKey);
      final items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      items.add(data);
      await prefs.setString(_localClassroomRequestsKey, jsonEncode(items));
    } else {
      await _firestore.collection('classroomRequests').doc(id).set(data);
    }
  }

  /// Aprueba o rechaza una solicitud; solo las aprobadas reservan el aula semanalmente.
  /// Comprueba disponibilidad y evita solapamientos con otras solicitudes aprobadas.
  Future<void> decideClassroomRequest({
    required String requestId,
    required bool approve,
    required AppUser admin,
    String observation = '',
  }) async {
    if (admin.role != UserRole.admin) throw Exception('Solo el administrador puede resolver solicitudes.');
    if (!approve && observation.trim().isEmpty) {
      throw Exception('Indique el motivo para rechazar la solicitud.');
    }
    Map<String, dynamic>? request;
    List<Map<String, dynamic>> requests;
    List<Map<String, dynamic>> rooms;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final requestsRaw = prefs.getString(_localClassroomRequestsKey);
      requests = requestsRaw == null ? <Map<String, dynamic>>[] : (jsonDecode(requestsRaw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final roomsRaw = prefs.getString(_localClassroomsKey);
      rooms = roomsRaw == null ? <Map<String, dynamic>>[] : (jsonDecode(roomsRaw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final requestMatches = requests.where((item) => item['id'] == requestId);
      request = requestMatches.isEmpty ? null : requestMatches.first;
    } else {
      final requestDoc = await _firestore.collection('classroomRequests').doc(requestId).get();
      if (!requestDoc.exists) throw Exception('La solicitud ya no existe.');
      request = <String, dynamic>{'id': requestDoc.id, ...requestDoc.data()!};
      final roomSnapshot = await _firestore.collection('classrooms').get();
      rooms = roomSnapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
      final requestsSnapshot = await _firestore.collection('classroomRequests').get();
      requests = requestsSnapshot.docs.map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()}).toList();
    }
    if (request == null) throw Exception('No se encontró la solicitud.');
    if (request['status'] != 'PENDIENTE') throw Exception('La solicitud ya fue revisada.');
    if (approve) {
      final roomMatches = rooms.where((item) => item['id'] == request!['classroomId']);
      final room = roomMatches.isEmpty ? null : roomMatches.first;
      if (room == null || room['active'] != true) throw Exception('El aula ya no está activa.');
      _checkRequestAgainstRoom(request, room, requests);
    }
    final now = DateTime.now().toIso8601String();
    request['status'] = approve ? 'APROBADA' : 'RECHAZADA';
    request['updatedAt'] = now;
    request['decisionBy'] = admin.uid;
    request['decisionByName'] = admin.name;
    request['decisionAt'] = now;
    request['decisionObservation'] = observation.trim();
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localClassroomRequestsKey, jsonEncode(requests));
    } else {
      await _firestore.collection('classroomRequests').doc(requestId).update({
        'status': request['status'],
        'updatedAt': now,
        'decisionBy': admin.uid,
        'decisionByName': admin.name,
        'decisionAt': now,
        'decisionObservation': observation.trim(),
      });
    }
  }

  /// Valida que no haya horas inválidas ni bloques solapados en una misma solicitud.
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

  /// Comprueba que los bloques solicitados están disponibles y no tienen reservas aprobadas encima.
  void _checkRequestAgainstRoom(Map<String, dynamic> request, Map<String, dynamic> room, List<Map<String, dynamic>> requests) {
    final availability = ((room['weeklyHours'] as List?) ?? const [])
        .whereType<Map>().map((slot) => Map<String, String>.from(slot.map((key, value) => MapEntry(key.toString(), value.toString())))).toList();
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
        if (other['id'] == request['id'] || other['status'] != 'APROBADA') continue;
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
              throw Exception('El aula ya tiene una solicitud aprobada que se cruza el ${slot['day']}.');
            }
            throw Exception('El profesor ya tiene otro horario aprobado que se cruza el ${slot['day']}.');
          }
        }
      }
    }
  }

  int _timeToMinutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return -1;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return -1;
    return hour * 60 + minute;
  }


  /// Agrega una unidad al catálogo; solo administración puede hacerlo.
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

  /// Consulta los perfiles existentes para que administración asigne roles y unidades.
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

  /// Crea una cuenta de acceso y guarda su perfil desde Administración.
  /// Usa una instancia secundaria de Authentication para mantener abierta la sesión del administrador.
  /// Firestore se escribe con la sesión principal, cuyas reglas deben permitirlo a administradores activos.
  Future<void> createUserAccount({
    required String name,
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

  /// Envía a una persona el enlace oficial de Firebase para cambiar su contraseña.
  /// No modifica la contraseña directamente ni requiere Cloud Functions.
  /// Crea el perfil de una cuenta que ya existe en Firebase Authentication.
  /// El UID debe ser el de esa cuenta para que pueda iniciar sesión.
  /// Las credenciales se crean en Authentication, no desde este documento.
  Future<void> createUserProfile({
    required String uid,
    required String name,
    required String email,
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
    final reference = _firestore.collection('users').doc(cleanUid);
    final existing = await reference.get();
    if (existing.exists) {
      throw Exception('Ya existe un perfil para ese UID.');
    }
    final profile = <String, dynamic>{
      'name': cleanName,
      'email': cleanEmail,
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

  /// Actualiza los permisos y la sede de un perfil existente.
  /// El estado activo controla si la persona puede usar DeclaraHorario.
  Future<void> updateUserProfile({
    required String uid,
    required String name,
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
    final isAdmin = normalizedRole == 'admin' || normalizedRole == 'administrator';
    if (!isAdmin && (campusId.trim().isEmpty || campusName.trim().isEmpty)) {
      throw Exception('Seleccione la sede del usuario.');
    }
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw Exception('Digite el nombre completo.');
    final updates = <String, dynamic>{
      'name': cleanName,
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

  /// Lista las declaraciones que corresponden al rol de la sesión actual.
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
      query = query.where('supervisorUid', isEqualTo: user.uid).where('state', whereIn: ['PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'DEVUELTA']);
    }
    final snapshot = await query.get();
    final result = snapshot.docs
        .map((doc) => Declaration.fromMap({...doc.data(), 'id': doc.id}))
        .toList();
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  /// Escucha los cambios de las declaraciones permitidas para el usuario.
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
      query = query.where('supervisorUid', isEqualTo: user.uid).where(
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

  /// Guarda una declaración completa; los cambios de versión los controla el servicio de aplicación.
  Future<void> save(Declaration declaration) async {
    if (useFirebase) {
      await _firestore
          .collection('declarations')
          .doc(declaration.id)
          .set(declaration.toMap());
      return;
    }

    final all = await _readLocal();
    final index = all.indexWhere((item) => item.id == declaration.id);
    if (index < 0) {
      all.add(declaration);
    } else {
      all[index] = declaration;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localKey,
      jsonEncode(all.map((item) => item.toMap()).toList()),
    );
  }

  /// Sube un PDF a Cloud Storage cuando se usa Firebase.
  Future<String?> uploadFinalPdf(String declarationId, Uint8List bytes) async {
    if (!useFirebase) return null;
    final reference = _storage.ref('pdf/$declarationId/final.pdf');
    await reference.putData(
      bytes,
      SettableMetadata(contentType: 'application/pdf'),
    );
    return reference.getDownloadURL();
  }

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
