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
  static const String _localCampusesKey = 'declarahorario.campuses.v1';
  static const String _localCampusesInitializedKey = 'declarahorario.campuses.initialized';
  static const String _localClassroomsKey = 'declarahorario.classrooms.v1';
  static const String _localCoursesKey = 'declarahorario.courses.v1';
  static const String _localAssignmentsKey = 'declarahorario.teachingAssignments.v1';
  static const String _localSpecialRequestsKey = 'declarahorario.specialClassroomRequests.v1';
  static const String _localClassroomRequestsKey = 'declarahorario.classroomRequests.v1';
  static const String _localClassroomBlocksKey = 'declarahorario.classroomScheduleBlocks.v1';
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
    if (useFirebase && id.trim().isNotEmpty) {
      final existingPeriod = await _firestore.collection('periods').doc(periodId).get();
      final previousName = (existingPeriod.data()?['name'] ?? '').toString();
      if (existingPeriod.exists && previousName.isNotEmpty && previousName != cleanName) {
        final linked = await _firestore.collection('declarations')
            .where('periodId', isEqualTo: periodId).limit(1).get();
        final legacyLinked = await _firestore.collection('declarations')
            .where('period', isEqualTo: previousName).limit(1).get();
        if (linked.docs.isNotEmpty || legacyLinked.docs.isNotEmpty) {
          throw Exception('No se puede cambiar el nombre de un ciclo que ya tiene declaraciones asociadas. Puede modificar sus fechas o disponibilidad.');
        }
      }
    }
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
    List<String> names;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      names = prefs.getStringList(_localUnitsKey) ?? <String>[];
    } else {
      final snapshot = await _firestore.collection('units').get();
      names = snapshot.docs
          .map((doc) => (doc.data()['name'] ?? '').toString().trim())
          .toList();
    }
    final campusNames = (await listCampuses(includeInactive: true))
        .map((campus) => _unitKey((campus['name'] ?? '').toString()))
        .toSet();
    return _uniqueUnits(names)
        .where((unit) => !campusNames.contains(_unitKey(unit)))
        .toList();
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


  /// Carga o crea las sedes institucionales iniciales.
  /// Conserva los identificadores existentes para no romper perfiles ni aulas.
  /// Permite ampliar el catálogo desde la administración del sistema.
  Future<void> ensureDefaultCampuses() async {
    const defaults = <String, String>{
      'sur': 'Sede del Sur',
      'pacifico': 'Sede del Pacífico',
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_localCampusesInitializedKey) == true) return;
      final raw = prefs.getString(_localCampusesKey);
      final campuses = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
      if (campuses.isEmpty) {
        for (final entry in defaults.entries) {
          campuses.add({'id': entry.key, 'name': entry.value, 'active': true});
        }
        await prefs.setString(_localCampusesKey, jsonEncode(campuses));
      }
      await prefs.setBool(_localCampusesInitializedKey, true);
      return;
    }
    final campusesCollection = _firestore.collection('campuses');
    final metadataReference = campusesCollection.doc('_catalog');
    final metadata = await metadataReference.get();
    if (metadata.data()?['initialized'] == true) return;

    final catalog = await campusesCollection.get();
    final campusDocuments = catalog.docs.where((doc) => doc.id != '_catalog');
    final batch = _firestore.batch();
    if (campusDocuments.isEmpty) {
      for (final entry in defaults.entries) {
        batch.set(campusesCollection.doc(entry.key), {
          'name': entry.value,
          'active': true,
          'createdAt': DateTime.now().toIso8601String(),
          'updatedAt': DateTime.now().toIso8601String(),
        });
      }
    }
    batch.set(metadataReference, {
      'initialized': true,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    await batch.commit();
  }

  /// Consulta las sedes registradas en el catálogo institucional.
  /// Permite incluir sedes inactivas para su mantenimiento administrativo.
  /// Devuelve identificador, nombre y estado de cada sede.
  Future<List<Map<String, dynamic>>> listCampuses({bool includeInactive = false}) async {
    List<Map<String, dynamic>> campuses;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localCampusesKey);
      campuses = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
    } else {
      final snapshot = await _firestore.collection('campuses').get();
      campuses = snapshot.docs.where((doc) => doc.id != '_catalog').map((doc) => <String, dynamic>{
        'id': doc.id,
        ...doc.data(),
      }).toList();
    }
    if (!includeInactive) campuses = campuses.where((item) => item['active'] != false).toList();
    campuses.sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
    return campuses;
  }

  /// Crea o modifica una sede del catálogo institucional.
  /// Valida el nombre y mantiene el identificador estable al editar.
  /// Actualiza los nombres asociados a perfiles y aulas existentes.
  Future<void> saveCampus({String id = '', required String name}) async {
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleanName.isEmpty) throw Exception('Digite el nombre de la sede.');
    final existing = await listCampuses(includeInactive: true);
    if (existing.any((item) => (item['name'] ?? '').toString().toLowerCase() == cleanName.toLowerCase() && item['id'] != id)) {
      throw Exception('Ya existe una sede con ese nombre.');
    }
    var campusId = id.trim().isEmpty ? _unitId(cleanName) : id.trim();
    if (campusId.isEmpty) throw Exception('El nombre no genera un identificador válido.');
    if (id.trim().isEmpty) {
      final baseId = campusId;
      var suffix = 2;
      while (existing.any((item) => item['id'] == campusId)) {
        campusId = '$baseId-$suffix';
        suffix++;
      }
    }
    final now = DateTime.now().toIso8601String();
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final campuses = await listCampuses(includeInactive: true);
      final index = campuses.indexWhere((item) => item['id'] == campusId);
      final stored = <String, dynamic>{'id': campusId, 'name': cleanName, 'active': true, 'updatedAt': now};
      if (index < 0) {
        stored['createdAt'] = now;
        campuses.add(stored);
      } else {
        stored['createdAt'] = campuses[index]['createdAt'] ?? now;
        campuses[index] = stored;
      }
      await prefs.setString(_localCampusesKey, jsonEncode(campuses));
      return;
    }
    final reference = _firestore.collection('campuses').doc(campusId);
    final old = await reference.get();
    await reference.set({
      'name': cleanName,
      'active': true,
      'createdAt': old.data()?['createdAt'] ?? now,
      'updatedAt': now,
    }, SetOptions(merge: true));
    if (old.exists && (old.data()?['name'] ?? '') != cleanName) {
      final users = await _firestore.collection('users').where('campusId', isEqualTo: campusId).get();
      final rooms = await _firestore.collection('classrooms').where('campusId', isEqualTo: campusId).get();
      final batch = _firestore.batch();
      for (final doc in users.docs) {
        batch.update(doc.reference, {'campusName': cleanName, 'updatedAt': now});
      }
      for (final doc in rooms.docs) {
        batch.update(doc.reference, {'campusName': cleanName, 'updatedAt': now});
      }
      if (users.docs.length + rooms.docs.length > 0) await batch.commit();
    }
  }

  /// Elimina una sede que no tenga información asociada.
  /// Protege perfiles, aulas, declaraciones y reservas históricas.
  /// Evita dejar referencias huérfanas en el sistema.
  Future<bool> deleteCampus(String campusId) async {
    final id = campusId.trim();
    if (id.isEmpty) throw Exception('Seleccione una sede válida.');
    final remainingActive = (await listCampuses()).where((item) => item['id'] != id).toList();
    if (remainingActive.isEmpty) {
      throw Exception('Debe conservar al menos una sede activa en el sistema.');
    }

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final campuses = await listCampuses(includeInactive: true);
      final declarations = await _readLocal();
      final classrooms = await listClassrooms(activeOnly: false);
      final courses = await listCourses(activeOnly: false);
      final rawRequests = prefs.getString(_localClassroomRequestsKey);
      final requests = rawRequests == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(rawRequests) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
      final hasReferences = declarations.any((item) => item.campusId == id)
          || classrooms.any((item) => item['campusId'] == id)
          || courses.any((item) => item['campusId'] == id)
          || requests.any((item) => item['campusId'] == id);
      if (hasReferences) {
        for (final campus in campuses) {
          if (campus['id'] == id) campus['active'] = false;
        }
        await prefs.setString(_localCampusesKey, jsonEncode(campuses));
        return false;
      }
      campuses.removeWhere((item) => item['id'] == id);
      await prefs.setString(_localCampusesKey, jsonEncode(campuses));
      return true;
    }

    final checks = [
      _firestore.collection('users').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('classrooms').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('courses').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('declarations').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('classroomRequests').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('classroomAvailability').where('campusId', isEqualTo: id).limit(1),
      _firestore.collection('classroomLocks').where('campusId', isEqualTo: id).limit(1),
    ];
    var hasReferences = false;
    for (final query in checks) {
      final snapshot = await query.get();
      if (snapshot.docs.isNotEmpty) {
        hasReferences = true;
        break;
      }
    }
    final reference = _firestore.collection('campuses').doc(id);
    if (hasReferences) {
      await reference.update({
        'active': false,
        'updatedAt': DateTime.now().toIso8601String(),
      });
      return false;
    }
    await reference.delete();
    return true;
  }

  /// Reactiva una sede previamente retirada del catálogo.
  /// Conserva su identificador para mantener las referencias históricas.
  /// Permite volver a asignarla en perfiles y aulas.
  Future<void> activateCampus(String campusId) async {
    final id = campusId.trim();
    if (id.isEmpty) throw Exception('Seleccione una sede válida.');
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final campuses = await listCampuses(includeInactive: true);
      final index = campuses.indexWhere((item) => item['id'] == id);
      if (index < 0) throw Exception('La sede ya no existe.');
      campuses[index]['active'] = true;
      campuses[index]['updatedAt'] = DateTime.now().toIso8601String();
      await prefs.setString(_localCampusesKey, jsonEncode(campuses));
      return;
    }
    final reference = _firestore.collection('campuses').doc(id);
    final snapshot = await reference.get();
    if (!snapshot.exists) throw Exception('La sede ya no existe.');
    await reference.update({
      'active': true,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Desactiva una sede y conserva sus datos históricos.
  /// Comprueba que el sistema mantenga al menos una sede activa.
  /// Impide nuevas asignaciones sin eliminar usuarios ni declaraciones.
  Future<void> deactivateCampus(String campusId) async {
    final id = campusId.trim();
    if (id.isEmpty) throw Exception('Seleccione una sede válida.');
    final active = await listCampuses();
    if (active.length <= 1 && active.any((item) => item['id'] == id)) {
      throw Exception('Debe conservar al menos una sede activa en el sistema.');
    }
    final now = DateTime.now().toIso8601String();
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final campuses = await listCampuses(includeInactive: true);
      final index = campuses.indexWhere((item) => item['id'] == id);
      if (index < 0) throw Exception('La sede ya no existe.');
      campuses[index]['active'] = false;
      campuses[index]['updatedAt'] = now;
      await prefs.setString(_localCampusesKey, jsonEncode(campuses));
      return;
    }
    final reference = _firestore.collection('campuses').doc(id);
    final snapshot = await reference.get();
    if (!snapshot.exists) throw Exception('La sede ya no existe.');
    await reference.update({'active': false, 'updatedAt': now});
  }

  /// Comprueba que una sede permita crear o enviar trámites nuevos.
  /// Mantiene disponible la consulta de declaraciones históricas.
  /// Rechaza operaciones nuevas cuando la administración desactiva la sede.
  Future<void> ensureCampusActive(String campusId) async {
    final id = campusId.trim();
    if (id.isEmpty) throw Exception('El perfil no tiene una sede asignada.');
    if (!useFirebase) await ensureDefaultCampuses();
    final campuses = await listCampuses(includeInactive: true);
    final matching = campuses.where((item) => (item['id'] ?? '').toString() == id).toList();
    if (matching.isEmpty || matching.first['active'] != true) {
      throw Exception('La sede asignada está inactiva. Puede consultar el historial, pero no crear ni enviar nuevas declaraciones.');
    }
  }

  /// Elimina un ciclo del catálogo y cierra sus declaraciones históricas.
  /// Conserva firmas, versiones, nombramientos, reservas y horarios asociados.
  /// Registra el estado anterior y agrega el evento "Ciclo cerrado" al historial.
  Future<void> deletePeriod(String periodId) async {
    final id = periodId.trim();
    if (id.isEmpty || id == 'current') {
      throw Exception('Seleccione un ciclo válido.');
    }

    final periods = await listPeriods();
    final matches = periods.where((item) =>
        (item['id'] ?? item['periodId'] ?? '').toString() == id).toList();
    if (matches.isEmpty) throw Exception('El ciclo ya no existe.');
    final period = matches.first;
    final name = (period['name'] ?? '').toString();
    if (name.trim().isEmpty) throw Exception('El ciclo no tiene un nombre válido.');

    final now = DateTime.now().toIso8601String();
    final actorUid = useFirebase
        ? (FirebaseAuth.instance.currentUser?.uid ?? '')
        : 'local-admin';

    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final declarations = await _readLocal();
      final updatedDeclarations = declarations.map((declaration) {
        final belongsToPeriod = declaration.periodId == id ||
            declaration.period.trim() == name.trim();
        if (!belongsToPeriod || declaration.state == 'CICLO_CERRADO') {
          return declaration;
        }
        final event = AuditEvent(
          event: 'Ciclo cerrado',
          userId: actorUid,
          userName: 'Administración',
          dateTime: now,
          version: declaration.version,
          previousState: declaration.state,
          newState: 'CICLO_CERRADO',
          observation: 'El ciclo "$name" fue eliminado del catálogo. Se conserva el trámite como información histórica.',
        );
        return declaration.copyWith(
          state: 'CICLO_CERRADO',
          updatedAt: now,
          events: [...declaration.events, event],
        );
      }).toList();
      await prefs.setString(
        _localKey,
        jsonEncode(updatedDeclarations.map((item) => item.toMap()).toList()),
      );

      final rawPeriods = prefs.getString(_localPeriodsKey);
      final storedPeriods = rawPeriods == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(rawPeriods) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
      storedPeriods.removeWhere((item) =>
          (item['id'] ?? item['periodId'] ?? '').toString() == id);
      await prefs.setString(_localPeriodsKey, jsonEncode(storedPeriods));

      if (prefs.getString('declarahorario.period.id') == id) {
        if (storedPeriods.isNotEmpty) {
          final next = storedPeriods.first;
          await prefs.setString('declarahorario.period.id',
              (next['id'] ?? next['periodId'] ?? '').toString());
          await prefs.setString(_localPeriodKey, (next['name'] ?? '').toString());
          await prefs.setBool(_localPeriodEnabledKey, next['active'] == true);
        } else {
          await prefs.remove('declarahorario.period.id');
          await prefs.remove(_localPeriodKey);
          await prefs.setBool(_localPeriodEnabledKey, false);
        }
      }
      return;
    }

    // Se consultan ambas claves para incluir documentos antiguos que no tengan periodId.
    final byId = await _firestore.collection('declarations')
        .where('periodId', isEqualTo: id).get();
    final byName = await _firestore.collection('declarations')
        .where('period', isEqualTo: name).get();
    final declarationsById = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    for (final document in [...byId.docs, ...byName.docs]) {
      declarationsById[document.id] = document;
    }

    // Firestore admite hasta 500 escrituras por lote; se usan lotes de 400.
    final documents = declarationsById.values.toList();
    for (var offset = 0; offset < documents.length; offset += 400) {
      final batch = _firestore.batch();
      final end = (offset + 400 < documents.length) ? offset + 400 : documents.length;
      for (final document in documents.sublist(offset, end)) {
        final data = document.data();
        final previousState = (data['state'] ?? 'BORRADOR').toString();
        if (previousState == 'CICLO_CERRADO') continue;
        final version = (data['version'] as num?)?.toInt() ?? 1;
        final events = (data['events'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)).toList();
        events.add(AuditEvent(
          event: 'Ciclo cerrado',
          userId: actorUid,
          userName: 'Administración',
          dateTime: now,
          version: version,
          previousState: previousState,
          newState: 'CICLO_CERRADO',
          observation: 'El ciclo "$name" fue eliminado del catálogo. Se conserva el trámite como información histórica.',
        ).toMap());
        batch.update(document.reference, {
          'state': 'CICLO_CERRADO',
          'stateBeforeCycleClosure': previousState,
          'cycleClosedAt': now,
          'cycleClosedBy': actorUid,
          'events': events,
          'updatedAt': now,
        });
      }
      await batch.commit();
    }

    // El período se retira del catálogo solo después de cerrar todos sus trámites.
    // Las reservas y disponibilidades no se borran: conservan la evidencia histórica.
    final currentRef = _firestore.collection('periods').doc('current');
    final currentSnapshot = await currentRef.get();
    if ((currentSnapshot.data()?['periodId'] ?? '').toString() == id) {
      final next = periods.where((item) =>
          (item['id'] ?? item['periodId'] ?? '').toString() != id &&
          item['active'] == true).toList()
        ..sort((a, b) => (b['startDate'] ?? '').toString()
            .compareTo((a['startDate'] ?? '').toString()));
      if (next.isEmpty) {
        await currentRef.delete();
      } else {
        final selected = next.first;
        await currentRef.set({
          'periodId': selected['id'] ?? selected['periodId'],
          'name': selected['name'],
          'active': selected['active'] == true,
          'startDate': selected['startDate'] ?? '',
          'endDate': selected['endDate'] ?? '',
          'updatedAt': now,
        });
      }
    }
    await _firestore.collection('periods').doc(id).delete();
  }

  /// Elimina una unidad académica que no tenga perfiles ni declaraciones.
  /// Comprueba las referencias para conservar la trazabilidad histórica.
  /// Evita dejar usuarios vinculados a una unidad inexistente.
  Future<void> deleteUnit(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw Exception('Seleccione una unidad válida.');
    if (!useFirebase) {
      final declarations = await _readLocal();
      if (declarations.any((item) => _unitKey(item.unit) == _unitKey(cleanName))) {
        throw Exception('No se puede eliminar la unidad porque tiene declaraciones asociadas.');
      }
      final prefs = await SharedPreferences.getInstance();
      final units = prefs.getStringList(_localUnitsKey) ?? <String>[];
      units.removeWhere((item) => _unitKey(item) == _unitKey(cleanName));
      await prefs.setStringList(_localUnitsKey, units);
      return;
    }
    final users = await _firestore.collection('users').where('unit', isEqualTo: cleanName).limit(1).get();
    final declarations = await _firestore.collection('declarations').where('unit', isEqualTo: cleanName).limit(1).get();
    if (users.docs.isNotEmpty || declarations.docs.isNotEmpty) {
      throw Exception('No se puede eliminar la unidad porque tiene usuarios o declaraciones asociadas.');
    }
    final id = _unitId(cleanName);
    await _firestore.collection('units').doc(id).delete();
  }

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

  /// Consulta los cursos registrados, opcionalmente filtrados por sede.
  /// Los cursos inactivos se incluyen solo cuando se solicita expresamente.
  /// Devuelve los datos que utiliza el catálogo y el módulo de asignaciones.
  Future<List<Map<String, dynamic>>> listCourses({
    String? campusId,
    bool activeOnly = true,
  }) async {
    List<Map<String, dynamic>> courses;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localCoursesKey);
      courses = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('courses');
      if (campusId != null && campusId.trim().isNotEmpty) {
        query = query.where('campusId', isEqualTo: campusId.trim());
      }
      final snapshot = await query.get();
      courses = snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
    }
    courses = courses.where((course) {
      if (campusId != null && campusId.trim().isNotEmpty &&
          course['campusId'] != campusId.trim()) return false;
      if (activeOnly && course['active'] != true) return false;
      return true;
    }).toList();
    courses.sort((a, b) =>
        (a['name'] ?? '').toString().toLowerCase().compareTo(
            (b['name'] ?? '').toString().toLowerCase()));
    return courses;
  }

  /// Crea o modifica un curso y lo vincula obligatoriamente a una sede.
  /// Comprueba que el código no esté repetido dentro de esa sede.
  /// Mantiene el identificador estable para conservar futuras referencias.
  Future<void> saveCourse({
    String id = '',
    required String code,
    required String name,
    required String campusId,
    required bool active,
  }) async {
    final cleanCode = code.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '-');
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    final cleanCampusId = campusId.trim();
    if (cleanCode.isEmpty) throw Exception('Digite el código del curso.');
    if (cleanName.isEmpty) throw Exception('Digite el nombre del curso.');
    if (cleanCampusId.isEmpty) throw Exception('Seleccione la sede del curso.');
    await ensureDefaultCampuses();
    final campuses = await listCampuses();
    final campus = campuses.where((item) => item['id'] == cleanCampusId).toList();
    if (campus.isEmpty) throw Exception('La sede seleccionada no existe o está inactiva.');
    final existing = await listCourses(campusId: cleanCampusId, activeOnly: false);
    if (existing.any((item) =>
        (item['code'] ?? '').toString().toUpperCase() == cleanCode &&
        (item['id'] ?? '').toString() != id.trim())) {
      throw Exception('Ya existe un curso con ese código en la sede seleccionada.');
    }
    final courseId = id.trim().isEmpty
        ? 'curso-${DateTime.now().microsecondsSinceEpoch}'
        : id.trim();
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'id': courseId,
      'code': cleanCode,
      'name': cleanName,
      'campusId': cleanCampusId,
      'campusName': (campus.first['name'] ?? '').toString(),
      'active': active,
      'updatedAt': now,
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localCoursesKey);
      final items = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List).whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item)).toList();
      final index = items.indexWhere((item) => item['id'] == courseId);
      if (index >= 0) {
        data['createdAt'] = items[index]['createdAt'] ?? now;
        items[index] = data;
      } else {
        data['createdAt'] = now;
        items.add(data);
      }
      await prefs.setString(_localCoursesKey, jsonEncode(items));
      return;
    }
    final reference = _firestore.collection('courses').doc(courseId);
    final old = await reference.get();
    data['createdAt'] = old.data()?['createdAt'] ?? now;
    await reference.set(data);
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
    if (cleanName.isEmpty) throw Exception('Digite el nombre del aula.');
    await ensureDefaultCampuses();
    final campuses = await listCampuses();
    final campus = campuses.where((item) => item['id'] == campusId).toList();
    if (campus.isEmpty) throw Exception('Seleccione una sede activa del catálogo.');
    final campusName = (campus.first['name'] ?? '').toString();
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
      'campusName': campusName,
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
      await _checkRequestAgainstManualBlocks(request);
    }
  }

  /// Consulta bloqueos administrativos de una o varias franjas de aula.
  /// Filtra por sede y aula, conservando bloqueos activos del catálogo.
  /// Devuelve registros mínimos para representar la agenda.
  Future<List<Map<String, dynamic>>> listClassroomScheduleBlocks({
    required String campusId,
    required String classroomId,
    bool includeInactive = false,
  }) async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomBlocksKey);
      final items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      return items.where((item) =>
          (includeInactive || item['active'] == true) &&
          item['campusId'] == campusId && item['classroomId'] == classroomId).toList();
    }
    // Una sola condición evita depender de índices compuestos adicionales.
    // El filtro de aula y estado se aplica después de limitar por sede.
    final snapshot = await _firestore.collection('classroomScheduleBlocks')
        .where('campusId', isEqualTo: campusId)
        .get();
    return snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .where((item) => item['classroomId'] == classroomId &&
            (includeInactive || item['active'] == true))
        .toList();
  }

  /// Comprueba que una solicitud no se cruce con bloqueos administrativos.
  /// Compara sede, aula, ciclo, día e intervalos de todas las franjas.
  /// Se ejecuta antes de guardar o enviar una reserva pendiente o aprobada.
  Future<void> _checkRequestAgainstManualBlocks(Map<String, dynamic> request) async {
    if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) return;
    final campusId = (request['campusId'] ?? '').toString().trim();
    final classroomId = (request['classroomId'] ?? '').toString().trim();
    if (campusId.isEmpty || classroomId.isEmpty) return;
    final periodId = _effectivePeriodId(request);
    final blocks = await listClassroomScheduleBlocks(
      campusId: campusId,
      classroomId: classroomId,
    );
    for (final block in blocks) {
      final blockPeriodId = _effectivePeriodId(block);
      if (periodId.isNotEmpty && blockPeriodId.isNotEmpty && periodId != blockPeriodId) continue;
      final blockedStart = _timeToMinutes((block['startTime'] ?? '').toString());
      final blockedEnd = _timeToMinutes((block['endTime'] ?? '').toString());
      if (blockedStart < 0 || blockedEnd <= blockedStart) continue;
      final slots = ((request['weeklyHours'] as List?) ?? const [])
          .whereType<Map>()
          .map((slot) => Map<String, String>.from(
                slot.map((key, value) => MapEntry(key.toString(), value.toString())),
              ));
      for (final slot in slots) {
        if ((slot['day'] ?? '') != (block['day'] ?? '')) continue;
        final start = _timeToMinutes(slot['startTime'] ?? '');
        final end = _timeToMinutes(slot['endTime'] ?? '');
        if (start >= 0 && end > start && start < blockedEnd && end > blockedStart) {
          throw Exception(
            'El aula ${block['classroomName'] ?? classroomId} tiene un bloqueo administrativo el ${block['day']} de ${block['startTime']} a ${block['endTime']}. Motivo: ${block['reason'] ?? 'No indicado'}.',
          );
        }
      }
    }
  }

  /// Registra un bloqueo administrativo de una hora en el aula.
  /// Rechaza bloques reservados y bloqueos que ya se encuentran activos.
  /// Conserva el motivo, el responsable y el período del bloqueo.
  Future<void> createClassroomScheduleBlock({
    required String campusId,
    required String classroomId,
    required String classroomName,
    required String periodId,
    required String periodName,
    required String day,
    required String startTime,
    required String endTime,
    required String reason,
    required AppUser actor,
  }) async {
    _ensureClassroomScheduleManager(actor, campusId);
    if (reason.trim().isEmpty) throw Exception('Indique el motivo del bloqueo.');
    if (!_classroomDays.contains(day)) throw Exception('Seleccione un día válido.');
    final start = _timeToMinutes(startTime);
    final end = _timeToMinutes(endTime);
    if (start < 420 || end > 1200 || end <= start || start == 720 || (start < 780 && end > 720)) {
      throw Exception('El bloqueo debe estar dentro del horario institucional y no puede incluir el descanso de 12:00 a 13:00.');
    }
    final campuses = await listCampuses();
    if (!campuses.any((item) => item['id'] == campusId && item['active'] == true)) {
      throw Exception('No se pueden crear bloqueos en una sede inactiva.');
    }
    final rooms = await listClassrooms(campusId: campusId, activeOnly: false);
    final room = rooms.where((item) => item['id'] == classroomId).toList();
    if (room.isEmpty) throw Exception('El aula seleccionada ya no existe.');
    if (room.first['active'] != true) throw Exception('No se pueden bloquear horas de un aula inactiva.');
    final availability = await listClassroomAvailability(campusId: campusId, classroomId: classroomId);
    for (final reservation in availability.where((item) => ['PENDIENTE', 'APROBADA'].contains(item['status']))) {
      final reservationPeriod = (reservation['periodId'] ?? '').toString();
      if (reservationPeriod.isNotEmpty && reservationPeriod != periodId) continue;
      for (final slot in _mapSlots(reservation['weeklyHours'])) {
        if (slot['day'] != day) continue;
        final reservedStart = _timeToMinutes(slot['startTime'] ?? '');
        final reservedEnd = _timeToMinutes(slot['endTime'] ?? '');
        if (start < reservedEnd && end > reservedStart) {
          throw Exception('No se puede bloquear este horario: ya existe una reserva pendiente o aprobada.');
        }
      }
    }
    final currentBlocks = await listClassroomScheduleBlocks(campusId: campusId, classroomId: classroomId);
    for (final block in currentBlocks.where((item) => (item['periodId'] ?? '') == periodId && item['day'] == day)) {
      final blockedStart = _timeToMinutes((block['startTime'] ?? '').toString());
      final blockedEnd = _timeToMinutes((block['endTime'] ?? '').toString());
      if (start < blockedEnd && end > blockedStart) throw Exception('Ese horario ya tiene un bloqueo administrativo.');
    }
    final now = DateTime.now().toIso8601String();
    final blockId = '${classroomId}_${periodId}_${day}_${startTime}_${DateTime.now().microsecondsSinceEpoch}'.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '-');
    final data = <String, dynamic>{
      'campusId': campusId,
      'classroomId': classroomId,
      'classroomName': classroomName,
      'periodId': periodId,
      'period': periodName,
      'day': day,
      'startTime': startTime,
      'endTime': endTime,
      'reason': reason.trim(),
      'active': true,
      'createdAt': now,
      'createdBy': actor.uid,
      'createdByName': actor.name,
      'updatedAt': now,
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomBlocksKey);
      final items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      items.add({'id': blockId, ...data});
      await prefs.setString(_localClassroomBlocksKey, jsonEncode(items));
      return;
    }
    await _firestore.collection('classroomScheduleBlocks').doc(blockId).set(data);
  }

  /// Libera un bloqueo administrativo sin eliminar su historial.
  /// Registra quién liberó la franja y el motivo del cambio.
  /// Mantiene la trazabilidad para futuras consultas de auditoría.
  Future<void> releaseClassroomScheduleBlock({
    required String blockId,
    required String reason,
    required AppUser actor,
  }) async {
    if (reason.trim().isEmpty) throw Exception('Indique el motivo por el que se libera el horario.');
    final now = DateTime.now().toIso8601String();
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localClassroomBlocksKey);
      final items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      final index = items.indexWhere((item) => item['id'] == blockId);
      if (index < 0) throw Exception('El bloqueo ya no existe.');
      _ensureClassroomScheduleManager(actor, (items[index]['campusId'] ?? '').toString());
      if (items[index]['active'] != true) throw Exception('El bloqueo ya no está activo.');
      items[index]['active'] = false;
      items[index]['releasedAt'] = now;
      items[index]['releasedBy'] = actor.uid;
      items[index]['releasedByName'] = actor.name;
      items[index]['releaseReason'] = reason.trim();
      items[index]['updatedAt'] = now;
      await prefs.setString(_localClassroomBlocksKey, jsonEncode(items));
      return;
    }
    final reference = _firestore.collection('classroomScheduleBlocks').doc(blockId);
    final snapshot = await reference.get();
    if (!snapshot.exists || snapshot.data()?['active'] != true) throw Exception('El bloqueo ya no está activo.');
    _ensureClassroomScheduleManager(actor, (snapshot.data()?['campusId'] ?? '').toString());
    await reference.update({
      'active': false,
      'releasedAt': now,
      'releasedBy': actor.uid,
      'releasedByName': actor.name,
      'releaseReason': reason.trim(),
      'updatedAt': now,
    });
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
    if (actor.role != UserRole.admin &&
        actor.role != UserRole.supervisor &&
        actor.role != UserRole.hr) {
      throw Exception('No tiene permisos para liberar horarios de aulas.');
    }
    if (reason.trim().isEmpty) throw Exception('Indique el motivo por el que se libera el horario.');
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
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) {
        throw Exception('Solo se pueden liberar bloques de una solicitud pendiente o aprobada.');
      }

      final currentBlocks = _mapSlots(request['weeklyHours']);
      final updatedBlocks = _subtractScheduleInterval(currentBlocks, slot);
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
      request['requestedWeeklyHours'] = originalBlocks;
      request['weeklyHours'] = updatedBlocks;
      request['removedSlots'] = removedBlocks;
      request['lastRemovalAt'] = now;
      request['lastRemovalBy'] = actor.uid;
      request['lastRemovalByName'] = actor.name;
      request['lastRemovalReason'] = reason.trim();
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
      if (!availabilitySnapshot.exists) {
        throw Exception('No existe el registro de disponibilidad. Actualice las reglas y sincronice las solicitudes desde Aulas.');
      }
      final preRequest = requestSnapshot.data()!;
      final roomId = (preRequest['classroomId'] ?? '').toString();
      final campusId = (preRequest['campusId'] ?? '').toString();
      _ensureClassroomScheduleManager(actor, campusId);
      final lockRef = _firestore.collection('classroomLocks').doc(roomId);
      final lockSnapshot = await transaction.get(lockRef);
      final request = <String, dynamic>{'id': requestSnapshot.id, ...preRequest};
      _checkScheduleRemovalPermission(request, actor);
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) {
        throw Exception('Solo se pueden liberar bloques de una solicitud pendiente o aprobada.');
      }

      final currentBlocks = _mapSlots(request['weeklyHours']);
      final updatedBlocks = _subtractScheduleInterval(currentBlocks, slot);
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

      transaction.update(requestRef, {
        'requestedWeeklyHours': originalBlocks,
        'weeklyHours': updatedBlocks,
        'removedSlots': removedBlocks,
        'lastRemovalAt': now,
        'lastRemovalBy': actor.uid,
        'lastRemovalByName': actor.name,
        'lastRemovalReason': reason.trim(),
        'updatedAt': now,
      });
      transaction.update(availabilityRef, {
        'weeklyHours': updatedBlocks,
        'updatedAt': now,
      });
      final lockRevision = (lockSnapshot.data()?['revision'] as num?)?.toInt() ?? 0;
      transaction.set(lockRef, {
        'campusId': campusId,
        'classroomId': roomId,
        'revision': lockRevision + 1,
        'lastRequestId': requestId,
        'updatedAt': now,
      });
    });
  }

  /// Resta una franja seleccionada de un bloque reservado.
  /// Divide el intervalo original cuando la liberación es parcial.
  /// Devuelve los segmentos que siguen ocupados en el aula.
  List<Map<String, String>> _subtractScheduleInterval(
    List<Map<String, String>> currentBlocks,
    Map<String, String> selected,
  ) {
    final day = (selected['day'] ?? '').trim();
    final selectedStart = _timeToMinutes(selected['startTime'] ?? '');
    final selectedEnd = _timeToMinutes(selected['endTime'] ?? '');
    if (day.isEmpty || selectedStart < 0 || selectedEnd <= selectedStart) {
      throw Exception('Seleccione una franja horaria válida para liberar.');
    }
    final updated = <Map<String, String>>[];
    var found = false;
    for (final block in currentBlocks) {
      if (block['day'] != day) {
        updated.add(Map<String, String>.from(block));
        continue;
      }
      final blockStart = _timeToMinutes(block['startTime'] ?? '');
      final blockEnd = _timeToMinutes(block['endTime'] ?? '');
      final contained = selectedStart >= blockStart && selectedEnd <= blockEnd;
      if (!contained) {
        updated.add(Map<String, String>.from(block));
        continue;
      }
      if (found) throw Exception('La franja seleccionada coincide con más de un bloque. Actualice la agenda.');
      found = true;
      if (blockStart < selectedStart) {
        updated.add({
          'day': day,
          'startTime': _minutesToTime(blockStart),
          'endTime': _minutesToTime(selectedStart),
        });
      }
      if (selectedEnd < blockEnd) {
        updated.add({
          'day': day,
          'startTime': _minutesToTime(selectedEnd),
          'endTime': _minutesToTime(blockEnd),
        });
      }
    }
    if (!found) {
      throw Exception('La hora seleccionada no está completamente dentro de una reserva vigente. Actualice la agenda.');
    }
    return updated;
  }

  /// Convierte minutos desde medianoche al formato de hora institucional.
  /// Conserva dos dígitos para horas y minutos.
  /// Devuelve el texto listo para guardar en los bloques horarios.
  String _minutesToTime(int value) =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';

  /// Gestiona la operación check Schedule Removal Permission.
  /// Valida los parámetros y las condiciones necesarias para realizar la operación.
  /// Guarda o devuelve el resultado requerido por las demás capas del sistema.
  /// Comprueba qué roles pueden administrar la agenda de aulas.
  /// Limita a superiores y RR. HH. a su propia sede.
  /// Mantiene el acceso global únicamente para Administración.
  void _ensureClassroomScheduleManager(AppUser actor, String campusId) {
    final allowed = actor.role == UserRole.admin ||
        actor.role == UserRole.supervisor ||
        actor.role == UserRole.hr;
    if (!allowed) throw Exception('Solo Administración, superiores y RR. HH. pueden administrar horarios de aulas.');
    if (actor.role != UserRole.admin && actor.campusId != campusId) {
      throw Exception('Solo puede administrar horarios de aulas de su sede.');
    }
  }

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
        final otherClassroomId = (other['classroomId'] ?? '').toString().trim();
        final requestedClassroomId = (request['classroomId'] ?? '').toString().trim();
        final otherOwnerUid = (other['ownerUid'] ?? '').toString().trim();
        final requestedOwnerUid = (request['ownerUid'] ?? '').toString().trim();
        final sameRoom = otherClassroomId.isNotEmpty && otherClassroomId == requestedClassroomId;
        final sameProfessor = otherOwnerUid.isNotEmpty && requestedOwnerUid.isNotEmpty && otherOwnerUid == requestedOwnerUid;
        if (!sameRoom && !sameProfessor) continue;
        final otherSlots = ((other['weeklyHours'] as List?) ?? const [])
            .whereType<Map>().map((item) => Map<String, String>.from(item.map((key, value) => MapEntry(key.toString(), value.toString()))));
        for (final occupied in otherSlots) {
          if (occupied['day'] != slot['day']) continue;
          final occupiedStart = _timeToMinutes(occupied['startTime'] ?? '');
          final occupiedEnd = _timeToMinutes(occupied['endTime'] ?? '');
          if (start < occupiedEnd && end > occupiedStart) {
            if (sameRoom) {
              throw Exception('El aula seleccionada ya tiene una reserva pendiente o aprobada el ${slot['day']} de ${occupied['startTime']} a ${occupied['endTime']}.');
            }
            throw Exception('Tu horario como profesor se cruza con otra declaración el ${slot['day']} de ${occupied['startTime']} a ${occupied['endTime']}, aunque el aula seleccionada esté libre.');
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
    await ensureDefaultCampuses();
    final campusNames = await listCampuses(includeInactive: true);
    if (_isCampusName(cleanName) || campusNames.any((item) => _unitKey((item['name'] ?? '').toString()) == _unitKey(cleanName))) {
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

  Map<String, dynamic> _campusDirectoryRecord(String uid, Map<String, dynamic> profile) => <String, dynamic>{
    'uid': uid,
    'name': (profile['name'] ?? '').toString(),
    'email': (profile['email'] ?? '').toString(),
    'role': (profile['role'] ?? '').toString(),
    'unit': (profile['unit'] ?? '').toString(),
    'active': profile['active'] == true,
    'campusId': (profile['campusId'] ?? '').toString(),
    'campusName': (profile['campusName'] ?? '').toString(),
    'supervisorUid': (profile['supervisorUid'] ?? '').toString(),
    'updatedAt': DateTime.now().toIso8601String(),
  };

  /// Sincroniza el directorio mínimo de profesores para superiores de sede.
  /// Omite identificación, teléfono y otros datos personales del perfil privado.
  /// Permite migrar perfiles existentes sin exponer la colección users.
  Future<void> syncCampusDirectory() async {
    if (!useFirebase) return;
    final users = await _firestore.collection('users').get();
    for (var start = 0; start < users.docs.length; start += 400) {
      final end = (start + 400 < users.docs.length) ? start + 400 : users.docs.length;
      final batch = _firestore.batch();
      for (final doc in users.docs.sublist(start, end)) {
        final profile = doc.data();
        final role = (profile['role'] ?? '').toString().toLowerCase();
        final campusId = (profile['campusId'] ?? '').toString();
        final isAdmin = role == 'admin' || role == 'administrator';
        final reference = _firestore.collection('campusDirectory').doc(doc.id);
        if (isAdmin || campusId.isEmpty) {
          batch.delete(reference);
        } else {
          batch.set(reference, _campusDirectoryRecord(doc.id, profile));
        }
      }
      await batch.commit();
    }
  }

  /// Consulta los perfiles registrados para su administración.
  /// Aplica el alcance de acceso permitido al usuario actual.
  /// Devuelve los perfiles que la interfaz puede mostrar.
  Future<List<Map<String, dynamic>>> listUserProfiles({String? campusId}) async {
    if (!useFirebase) {
      final demo = <Map<String, dynamic>>[
        {'uid': 'demo-declarant', 'name': 'María Fernanda Solís', 'email': 'declarante@ucr.ac.cr', 'role': 'declarant', 'active': true, 'campusId': 'sur', 'supervisorUid': 'demo-supervisor'},
      ];
      return campusId == null ? demo : demo.where((item) => item['campusId'] == campusId).toList();
    }
    final isCampusLookup = campusId != null && campusId.trim().isNotEmpty;
    final collection = isCampusLookup ? _firestore.collection('campusDirectory') : _firestore.collection('users');
    Query<Map<String, dynamic>> query = collection;
    if (isCampusLookup) query = query.where('campusId', isEqualTo: campusId!.trim());
    final snapshot = await query.get();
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
    await ensureDefaultCampuses();
    final campuses = await listCampuses();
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
    final campusMatches = campuses.where((item) => item['id'] == cleanCampusId).toList();
    final cleanCampusName = isAdmin ? '' : (campusMatches.isEmpty ? '' : (campusMatches.first['name'] ?? '').toString());
    if (!isAdmin && cleanCampusName.isEmpty) throw Exception('Seleccione una sede activa válida.');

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
      if (!isAdmin) {
        await _firestore.collection('campusDirectory').doc(createdUser.uid).set(_campusDirectoryRecord(createdUser.uid, profile));
      }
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
    if (!isAdmin) await _firestore.collection('campusDirectory').doc(cleanUid).set(_campusDirectoryRecord(cleanUid, profile));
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
    if (!isAdmin) {
      final campuses = await listCampuses();
      if (!campuses.any((item) => item['id'] == campusId.trim())) {
        throw Exception('La sede seleccionada no está activa o ya no existe.');
      }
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
    if (isAdmin) {
      await _firestore.collection('campusDirectory').doc(uid).delete();
    } else {
      final directory = <String, dynamic>{
        'uid': uid, 'name': cleanName, 'email': (await _firestore.collection('users').doc(uid).get()).data()?['email'] ?? '',
        'role': normalizedRole, 'unit': unit.trim(), 'active': active,
        'campusId': campusId.trim(), 'campusName': campusName.trim(), 'supervisorUid': supervisorUid.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };
      await _firestore.collection('campusDirectory').doc(uid).set(directory);
    }
  }

  /// Desactiva el acceso de una cuenta sin borrar su identidad histórica.
  /// Conserva el perfil para mantener la autoría de declaraciones y firmas.
  /// Permite reactivar la cuenta desde la administración cuando sea necesario.
  Future<void> setUserProfileActive(String uid, bool active) async {
    if (!useFirebase) throw Exception('Esta acción requiere Firebase.');
    if (uid.trim().isEmpty) throw Exception('Seleccione un usuario válido.');
    await _firestore.collection('users').doc(uid).update({
      'active': active,
      'updatedAt': DateTime.now().toIso8601String(),
      if (!active) 'deactivatedAt': DateTime.now().toIso8601String(),
      if (active) 'deactivatedAt': FieldValue.delete(),
    });
    final profile = (await _firestore.collection('users').doc(uid).get()).data();
    if (profile != null && !['admin','administrator'].contains((profile['role'] ?? '').toString().toLowerCase())) {
      await _firestore.collection('campusDirectory').doc(uid).set(_campusDirectoryRecord(uid, {...profile, 'active': active}));
    } else {
      await _firestore.collection('campusDirectory').doc(uid).delete();
    }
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
                ['PENDIENTE_ACEPTACION', 'RECHAZADA_POR_DECLARANTE', 'BORRADOR', 'VALIDADA', 'PENDIENTE_FIRMA_DECLARANTE', 'FIRMADA_POR_DECLARANTE', 'PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'RECIBIDA_RRHH', 'FINALIZADA', 'DEVUELTA', 'ANULADA', 'CICLO_CERRADO'].contains(item.state);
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
          .where('state', whereIn: ['PENDIENTE_ACEPTACION', 'RECHAZADA_POR_DECLARANTE', 'BORRADOR', 'VALIDADA', 'PENDIENTE_FIRMA_DECLARANTE', 'FIRMADA_POR_DECLARANTE', 'PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'RECIBIDA_RRHH', 'FINALIZADA', 'DEVUELTA', 'ANULADA', 'CICLO_CERRADO']);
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
            whereIn: ['PENDIENTE_ACEPTACION', 'RECHAZADA_POR_DECLARANTE', 'BORRADOR', 'VALIDADA', 'PENDIENTE_FIRMA_DECLARANTE', 'FIRMADA_POR_DECLARANTE', 'PENDIENTE_FIRMA_SUPERIOR', 'FIRMADA_POR_SUPERIOR', 'ENVIADA_A_RRHH', 'RECIBIDA_RRHH', 'FINALIZADA', 'DEVUELTA', 'ANULADA'],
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
    String supervisorUid = '',
  }) async {
    if (campusId.trim().isEmpty) {
      throw Exception('Su perfil no tiene una sede asignada. No se guardó el borrador.');
    }

    await ensureCampusActive(campusId);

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
        // El índice compartido permite revisar las aulas de la sede sin leer
        // información privada de otros profesores. La consulta adicional solo
        // obtiene las solicitudes del propietario autenticado para detectar sus
        // propios traslapes entre aulas distintas.
        final availability = await _loadClassroomAvailability(campusId: campusId);
        final ownRequests = await _loadOwnedClassroomRequests(
          campusId: campusId,
          ownerUid: ownerUid,
          supervisorUid: supervisorUid,
        );
        final currentPeriod = await getActivePeriod();
        final defaultId = (currentPeriod['id'] ?? currentPeriod['periodId'] ?? '').toString();
        final defaultName = (currentPeriod['name'] ?? '').toString();
        final merged = <String, Map<String, dynamic>>{};
        for (final item in availability) {
          final id = (item['requestId'] ?? item['id'] ?? '').toString();
          if (id.isEmpty) continue;
          merged[id] = <String, dynamic>{...item, 'id': id};
        }
        for (final item in ownRequests) {
          final id = (item['id'] ?? item['requestId'] ?? '').toString();
          if (id.isEmpty) continue;
          final storedPeriod = (item['period'] ?? item['periodName'] ?? '').toString().trim();
          final storedPeriodId = (item['periodId'] ?? '').toString().trim();
          merged[id] = <String, dynamic>{
            ...?merged[id],
            ...item,
            'id': id,
            'periodId': storedPeriodId.isNotEmpty
                ? storedPeriodId
                : storedPeriod.isNotEmpty
                    ? _periodId(storedPeriod)
                    : defaultId,
            'period': storedPeriod.isNotEmpty ? storedPeriod : defaultName,
          };
        }
        requests = merged.values.toList();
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
          'Firestore rechazó una consulta necesaria para validar el aula. '
          'No se guardó el borrador. Verifique que las reglas publicadas permitan '
          'leer classrooms y classroomAvailability de la misma sede. Cuando actúa un superior, '
          'también debe consultar classroomRequests mediante su supervisorUid; cuando actúa el profesor, '
          'mediante su propio ownerUid. Verifique que el perfil esté activo y que campusId sea correcto.',
        );
      }
      rethrow;
    }

    // Al editar o corregir una declaración, sus reservas anteriores no deben
    // competir contra los nuevos bloques del mismo trámite. Se excluye el trámite
    // completo, no solamente sus retenciones temporales, porque el controlador
    // vuelve a comprobar la disponibilidad antes de persistir el cambio.
    final currentDeclarationId = declarationId.trim();
    final blockingRequests = requests.where((request) {
      if (!['PENDIENTE', 'APROBADA'].contains(request['status'])) return false;
      final otherDeclarationId = (request['declarationId'] ?? '').toString().trim();
      if (currentDeclarationId.isNotEmpty && otherDeclarationId == currentDeclarationId) {
        return false;
      }
      return true;
    }).toList();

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
      await _checkRequestAgainstManualBlocks(proposed);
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
          supervisorUid: declaration.supervisorUid,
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
        supervisorUid: declaration.supervisorUid,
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

    if (declaration.state == 'VALIDADA') {
      // La validación solo cambia el estado y añade un evento.
      // Se utiliza una actualización parcial para conservar exactamente los
      // mapas históricos que ya están guardados en Firestore. Al reconstruir
      // el documento completo, los campos antiguos con valores predeterminados
      // podían cambiar de forma y hacer fallar sameDeclarationContent().
      if (declaration.events.isEmpty) {
        throw Exception('No se pudo registrar la validación porque falta el evento de auditoría.');
      }
      final validationEvent = declaration.events.last.toMap();
      try {
        await _firestore.collection('declarations').doc(declaration.id).update({
          'state': 'VALIDADA',
          'updatedAt': declaration.updatedAt,
          'currentResponsible': declaration.currentResponsible,
          'events': FieldValue.arrayUnion([validationEvent]),
        });
      } on FirebaseException catch (error) {
        if (error.code == 'permission-denied') {
          throw Exception(
            'Firestore rechazó el cambio del borrador a VALIDADA. '
            'La actualización conserva los datos del trámite y solo agrega el evento de auditoría. '
            'Verifique que firestore.rules publicado permita la transición BORRADOR → VALIDADA '
            'para el propietario activo de esta sede.',
          );
        }
        rethrow;
      }
      return;
    }

    if (declaration.state == 'ENVIADA_A_RRHH') {
      await _saveSupervisorApprovalAndForward(declaration);
      return;
    }

    await _firestore.collection('declarations').doc(declaration.id).set(declaration.toMap());
  }

  /// Guarda la firma del superior y envía el expediente a Recursos Humanos.
  /// Usa una actualización parcial para no reescribir nombramientos ni versiones.
  /// Conserva compatibilidad con expedientes que ya tenían firma superior intermedia.
  Future<void> _saveSupervisorApprovalAndForward(Declaration declaration) async {
    if (declaration.events.isEmpty) {
      throw Exception('No se pudo registrar la aprobación porque falta el evento de auditoría.');
    }
    final reference = _firestore.collection('declarations').doc(declaration.id);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      if (!snapshot.exists || snapshot.data() == null) {
        throw Exception('La declaración ya no existe. Actualice la bandeja e inténtelo de nuevo.');
      }
      final current = snapshot.data()!;
      final currentState = (current['state'] ?? '').toString();
      final currentSignatures = (current['signatures'] as List?) ?? const [];
      final nextSignatures = declaration.signatures.map((item) => item.toMap()).toList();
      final update = <String, dynamic>{
        'state': 'ENVIADA_A_RRHH',
        'updatedAt': declaration.updatedAt,
        'currentResponsible': declaration.currentResponsible,
        'events': FieldValue.arrayUnion([declaration.events.last.toMap()]),
      };

      if (currentState == 'PENDIENTE_FIRMA_SUPERIOR') {
        if (nextSignatures.length != currentSignatures.length + 1) {
          throw Exception('La firma del superior no coincide con la versión pendiente. Actualice la declaración.');
        }
        update['signatures'] = FieldValue.arrayUnion([nextSignatures.last]);
      } else if (currentState == 'FIRMADA_POR_SUPERIOR') {
        if (nextSignatures.length != currentSignatures.length) {
          throw Exception('El expediente ya tiene una firma superior registrada. Actualice la declaración.');
        }
      } else {
        throw Exception('La declaración ya cambió de estado. Actualice la bandeja antes de aprobarla.');
      }

      transaction.update(reference, update);
    });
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
    if (declaration.events.isEmpty) {
      throw Exception('No se pudo registrar la acción porque falta el evento de auditoría.');
    }

    // Los expedientes antiguos no siempre tienen classroomRequests ni usan los
    // identificadores decl-ID-vX-aN. Se localizan los registros reales asociados
    // al expediente y se liberan solo los que todavía están activos.
    final requestItems = await _requestsForDeclarationTransition(declaration, declaration.state);
    final matchingRequests = requestItems.where((item) {
      final versionValue = item['declarationVersion'];
      final version = versionValue is num ? versionValue.toInt() : null;
      return version == null || version == declaration.version;
    }).toList();

    final availabilitySnapshot = await _firestore
        .collection('classroomAvailability')
        .where('campusId', isEqualTo: declaration.campusId)
        .get();
    final matchingAvailability = availabilitySnapshot.docs.where((document) {
      final data = document.data();
      final versionValue = data['declarationVersion'];
      final version = versionValue is num ? versionValue.toInt() : null;
      return data['declarationId'] == declaration.id &&
          (version == null || version == declaration.version);
    }).map((document) => <String, dynamic>{'id': document.id, ...document.data()}).toList();

    final requestIds = matchingRequests
        .map((item) => (item['id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
    final availabilityById = <String, Map<String, dynamic>>{
      for (final item in matchingAvailability)
        (item['id'] ?? '').toString(): item,
    };

    final now = DateTime.now().toIso8601String();
    final actorUid = declaration.events.last.userId;
    final declarationRef = _firestore.collection('declarations').doc(declaration.id);
    final requestReferences = {
      for (final id in requestIds) id: _firestore.collection('classroomRequests').doc(id),
    };
    // Include projections that survived an older partial write even when their
    // corresponding private request document is absent.
    final availabilityIds = <String>{
      ...availabilityById.keys,
      ...requestIds,
    };
    final availabilityReferences = {
      for (final id in availabilityIds)
        id: _firestore.collection('classroomAvailability').doc(id),
    };

    await _firestore.runTransaction((transaction) async {
      final declarationSnapshot = await transaction.get(declarationRef);
      if (!declarationSnapshot.exists || declarationSnapshot.data() == null) {
        throw Exception('La declaración ya no existe. Actualice la pantalla.');
      }
      final currentDeclaration = declarationSnapshot.data()!;
      final currentState = (currentDeclaration['state'] ?? '').toString();
      if (declaration.state == 'ANULADA' &&
          (currentState == 'FINALIZADA' || currentState == 'ANULADA' ||
           (currentState == 'CICLO_CERRADO' && currentDeclaration['stateBeforeCycleClosure'] == 'FINALIZADA'))) {
        throw Exception('No se puede anular un trámite que ya fue finalizado por RR. HH.');
      }

      final requestSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final entry in requestReferences.entries) {
        requestSnapshots[entry.key] = await transaction.get(entry.value);
      }
      final availabilitySnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final entry in availabilityReferences.entries) {
        availabilitySnapshots[entry.key] = await transaction.get(entry.value);
      }

      // Build the actual release set from records that still exist. Pending
      // records can be released on return/cancellation. Approved records are
      // released only by an administrator when cancelling an unfinalized file.
      final requestIdsToRelease = <String>[];
      final availabilityIdsToRelease = <String>[];
      for (final entry in requestSnapshots.entries) {
        final snapshot = entry.value;
        if (!snapshot.exists || snapshot.data() == null) continue;
        final data = snapshot.data()!;
        if (data['declarationId'] != declaration.id || data['campusId'] != declaration.campusId) continue;
        final versionValue = data['declarationVersion'];
        if (versionValue is num && versionValue.toInt() != declaration.version) continue;
        final status = (data['status'] ?? '').toString();
        final releasable = status == 'PENDIENTE' ||
            (declaration.state == 'ANULADA' && status == 'APROBADA');
        if (!releasable) continue;
        requestIdsToRelease.add(entry.key);

        final availability = availabilitySnapshots[entry.key];
        if (availability != null && availability.exists && availability.data() != null) {
          final availabilityData = availability.data()!;
          if (availabilityData['declarationId'] == declaration.id &&
              availabilityData['campusId'] == declaration.campusId &&
              ['PENDIENTE', 'APROBADA'].contains(availabilityData['status'])) {
            availabilityIdsToRelease.add(entry.key);
          }
        }
      }

      // Also release a legacy availability projection linked to this declaration
      // even if its matching classroomRequests document was never created.
      for (final entry in availabilitySnapshots.entries) {
        final snapshot = entry.value;
        if (!snapshot.exists || snapshot.data() == null || availabilityIdsToRelease.contains(entry.key)) continue;
        final data = snapshot.data()!;
        if (data['declarationId'] != declaration.id || data['campusId'] != declaration.campusId) continue;
        final versionValue = data['declarationVersion'];
        if (versionValue is num && versionValue.toInt() != declaration.version) continue;
        final status = (data['status'] ?? '').toString();
        if (status == 'PENDIENTE' || (declaration.state == 'ANULADA' && status == 'APROBADA')) {
          availabilityIdsToRelease.add(entry.key);
        }
      }

      final roomByAvailabilityId = <String, String>{};
      for (final id in availabilityIdsToRelease) {
        final data = availabilitySnapshots[id]?.data();
        final classroomId = (data?['classroomId'] ?? '').toString();
        if (classroomId.isNotEmpty) roomByAvailabilityId[id] = classroomId;
      }
      final roomIds = roomByAvailabilityId.values.toSet().toList()..sort();
      final lockSnapshots = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final roomId in roomIds) {
        lockSnapshots[roomId] = await transaction.get(
          _firestore.collection('classroomLocks').doc(roomId),
        );
      }

      // All reads are complete. Write only records that actually exist.
      for (final id in requestIdsToRelease) {
        transaction.update(requestReferences[id]!, {
          'status': 'LIBERADA',
          'updatedAt': now,
          'decisionBy': actorUid,
          'decisionAt': now,
          'decisionObservation': declaration.state == 'DEVUELTA'
              ? 'Reserva temporal liberada porque la declaración fue devuelta para corrección.'
              : 'Reserva liberada porque la declaración fue anulada por administración.',
        });
      }
      for (final id in availabilityIdsToRelease) {
        transaction.update(availabilityReferences[id]!, {
          'status': 'LIBERADA',
          'updatedAt': now,
        });
      }
      for (final roomId in roomIds) {
        final relatedIds = roomByAvailabilityId.entries
            .where((entry) => entry.value == roomId)
            .map((entry) => entry.key)
            .toList();
        if (relatedIds.isEmpty) continue;
        final lockReference = _firestore.collection('classroomLocks').doc(roomId);
        final existing = lockSnapshots[roomId]!;
        final oldRevision = (existing.data()?['revision'] as num?)?.toInt() ?? 0;
        final lockData = <String, dynamic>{
          'campusId': declaration.campusId,
          'classroomId': roomId,
          'revision': oldRevision + 1,
          'lastRequestId': relatedIds.last,
          'updatedAt': now,
        };
        if (existing.exists) {
          transaction.update(lockReference, lockData);
        } else {
          transaction.set(lockReference, lockData);
        }
      }

      // A partial update preserves legacy fields and avoids reserializing old
      // appointment/signature maps. When there are no reservations, the document
      // still moves to its requested state and keeps an audit event.
      transaction.update(declarationRef, {
        'state': declaration.state,
        'updatedAt': declaration.updatedAt,
        'currentResponsible': declaration.currentResponsible,
        'events': FieldValue.arrayUnion([declaration.events.last.toMap()]),
      });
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
    final now = DateTime.now().toIso8601String();

    // No se exige que existan identificadores modernos: los expedientes creados
    // antes del índice de reservas pueden no tener registros asociados.
    for (final request in requests) {
      if (request['declarationId'] != declaration.id) continue;
      final versionValue = request['declarationVersion'];
      if (versionValue is num && versionValue.toInt() != declaration.version) continue;
      final status = (request['status'] ?? '').toString();
      if (status != 'PENDIENTE' &&
          !(declaration.state == 'ANULADA' && status == 'APROBADA')) continue;
      request['status'] = 'LIBERADA';
      request['updatedAt'] = now;
      request['decisionObservation'] = declaration.state == 'DEVUELTA'
        ? 'Reserva temporal liberada porque la declaración fue devuelta para corrección.'
        : 'Reserva liberada porque la declaración fue anulada por administración.';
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
        if (appointment.courseCode.isNotEmpty) 'courseCode': appointment.courseCode,
        if (appointment.courseName.isNotEmpty) 'courseName': appointment.courseName,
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
        supervisorUid: declaration.supervisorUid,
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
      ].where((item) {
        final sameDeclaration =
            (item['declarationId'] ?? '').toString().trim() == declaration.id.trim();
        return ['PENDIENTE', 'APROBADA'].contains(item['status']) &&
            !sameDeclaration;
      }).toList();

      for (final proposal in proposed) {
        final roomMatches = rooms.where((room) => room['id'] == proposal['classroomId']);
        if (roomMatches.isEmpty) throw Exception('El aula seleccionada ya no está activa en su sede.');
        _checkRequestAgainstRoom(
          proposal,
          roomMatches.first,
          [...active, ...proposed.where((other) => other['requestId'] != proposal['requestId'])],
        );
        await _checkRequestAgainstManualBlocks(proposal);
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
      (item['declarationId'] ?? '').toString().trim() != declaration.id.trim()).map((item) => <String, dynamic>{
        ...item,
        if ((item['periodId'] ?? '').toString().isEmpty) 'periodId': ((item['period'] ?? item['periodName'] ?? '').toString().isNotEmpty ? _periodId((item['period'] ?? item['periodName']).toString()) : defaultPeriodId),
        if ((item['period'] ?? item['periodName'] ?? '').toString().isEmpty && defaultPeriodName.isNotEmpty) 'period': defaultPeriodName,
      }).toList();
    for (final proposal in proposals) {
      final room = rooms.firstWhere((item) => item['id'] == proposal['classroomId']);
      _checkRequestAgainstRoom(proposal, room, [...active, ...proposals.where((item) => item['id'] != proposal['id'])]);
      await _checkRequestAgainstManualBlocks(proposal);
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
        if (appointment.courseCode.isNotEmpty) 'courseCode': appointment.courseCode,
        if (appointment.courseName.isNotEmpty) 'courseName': appointment.courseName,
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
      if (declaration.events.isEmpty) {
        throw Exception('No se pudo registrar el envío porque falta el evento de auditoría.');
      }
      await _firestore.collection('declarations').doc(declaration.id).update({
        'state': declaration.state,
        'updatedAt': declaration.updatedAt,
        'currentResponsible': declaration.currentResponsible,
        'events': FieldValue.arrayUnion([declaration.events.last.toMap()]),
      });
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
        supervisorUid: declaration.supervisorUid,
      );
      final existingRequests = [...availability, ...ownRequests];
      final activeRequests = existingRequests.where((request) =>
        ['PENDIENTE', 'APROBADA'].contains(request['status']) &&
        (request['declarationId'] ?? '').toString().trim() != declaration.id.trim()).toList();

      for (final proposed in proposals) {
        await _checkRequestAgainstManualBlocks(proposed);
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
          final declarationReference = _firestore.collection('declarations').doc(declaration.id);
          final declarationSnapshot = await transaction.get(declarationReference);
          if (!declarationSnapshot.exists || declarationSnapshot.data()?['state'] != 'FIRMADA_POR_DECLARANTE') {
            throw Exception('La declaración ya cambió de estado. Actualice el trámite antes de enviarlo al superior.');
          }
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

          if (declaration.events.isEmpty) {
            throw Exception('No se pudo registrar el envío porque falta el evento de auditoría.');
          }
          transaction.update(declarationReference, {
            'state': declaration.state,
            'updatedAt': declaration.updatedAt,
            'currentResponsible': declaration.currentResponsible,
            'events': FieldValue.arrayUnion([declaration.events.last.toMap()]),
          });
          for (final request in newRequests) {
            final requestId = request['id'].toString();
            // classroomRequests es el registro privado y mantiene su esquema estricto.
            // courseCode/courseName solo se conservan en el índice público mínimo.
            final privateRequest = Map<String, dynamic>.from(request)
              ..remove('courseCode')
              ..remove('courseName');
            transaction.set(
              _firestore.collection('classroomRequests').doc(requestId),
              privateRequest,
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
        (request['status'] == 'PENDIENTE' || request['status'] == 'APROBADA') &&
        (request['declarationId'] ?? '').toString().trim() != declaration.id.trim()).toList();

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
      await _checkRequestAgainstManualBlocks(request);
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
    if ((request['courseCode'] ?? '').toString().isNotEmpty) 'courseCode': request['courseCode'].toString(),
    if ((request['courseName'] ?? '').toString().isNotEmpty) 'courseName': request['courseName'].toString(),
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
      return requests
          .where((request) => (request['campusId'] ?? '').toString() == campusId.trim())
          .map((request) => <String, dynamic>{
            'id': request['id'], ..._availabilityRecord(request),
          })
          .toList();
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
    String supervisorUid = '',
  }) async {
    if (ownerUid.trim().isEmpty) return <Map<String, dynamic>>[];
    if (!useFirebase) {
      final requests = await _loadAllClassroomRequests(campusId: campusId);
      return requests.where((item) =>
          item['ownerUid'] == ownerUid &&
          (item['campusId'] ?? '').toString() == campusId.trim()).toList();
    }

    Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests')
        .where('campusId', isEqualTo: campusId.trim());
    final authenticatedUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final isAssignedSupervisor = supervisorUid.trim().isNotEmpty &&
        authenticatedUid == supervisorUid.trim();
    if (isAssignedSupervisor) {
      // El superior consulta solo las solicitudes vinculadas a su propia supervisión.
      // Firestore autoriza por supervisorUid, no por el ownerUid de otro profesor.
      query = query.where('supervisorUid', isEqualTo: supervisorUid.trim());
    } else {
      // El profesor (o un administrador con permiso global) consulta por propietario.
      query = query.where('ownerUid', isEqualTo: ownerUid.trim());
    }
    final snapshot = await query.get();
    return snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .where((item) => (item['ownerUid'] ?? '').toString() == ownerUid.trim())
        .toList();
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
          'Firestore denegó la lectura completa de classroomRequests. Esa consulta está reservada a la administración; '
          'los flujos de profesores y superiores deben usar classroomAvailability y las solicitudes propias de su ámbito.',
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

  /// Consulta las asignaciones académicas visibles para el perfil actual.
  /// El profesor solo recibe las propias y el superior las de su sede.
  /// Los administradores pueden consultar el conjunto institucional.
  Future<List<Map<String, dynamic>>> listTeachingAssignments(AppUser user) async {
    List<Map<String, dynamic>> items;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localAssignmentsKey);
      items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List)
          .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('teachingAssignments');
      if (user.role != UserRole.admin) query = query.where('campusId', isEqualTo: user.campusId);
      final snapshot = await query.get();
      items = snapshot.docs.map((d) => <String, dynamic>{'id': d.id, ...d.data()}).toList();
    }
    items = items.where((item) {
      if (user.role == UserRole.declarant) return item['teacherUid'] == user.uid;
      if (user.role == UserRole.supervisor) return item['campusId'] == user.campusId;
      return user.role == UserRole.admin || item['campusId'] == user.campusId;
    }).toList();
    items.sort((a, b) => (b['createdAt'] ?? '').toString().compareTo((a['createdAt'] ?? '').toString()));
    return items;
  }

  /// Consulta las asignaciones de toda la sede para construir las agendas de aulas.
  /// Solo devuelve datos del campus asociado al perfil autenticado.
  /// No concede permisos para modificar ni decidir asignaciones ajenas.
  Future<List<Map<String, dynamic>>> listCampusTeachingAssignments(AppUser user, {String? campusId}) async {
    final targetCampus = (campusId ?? user.campusId).trim();
    if (targetCampus.isEmpty || (user.role != UserRole.admin && targetCampus != user.campusId)) return <Map<String, dynamic>>[];
    final items = await _loadAssignmentsForCampus(targetCampus);
    return items.where((e) => !['REJECTED','CANCELLED'].contains(e['status'])).toList();
  }

  /// Crea una asignación de curso y aula a un profesor de la misma sede.
  /// Verifica curso, aula, ciclo, perfil y conflictos de horario antes de guardar.
  /// La asignación queda pendiente de aceptación del profesor.
  Future<void> createTeachingAssignment({
    required AppUser actor,
    required String teacherUid,
    required String courseId,
    required String classroomId,
    required String periodId,
    required List<String> days,
    required String startTime,
    required String endTime,
    String group = '',
    String notes = '',
  }) async {
    if (actor.role != UserRole.supervisor) {
      throw Exception('Solo el superior jerárquico puede asignar cursos.');
    }
    if (actor.campusId.trim().isEmpty) {
      throw Exception('El perfil del superior no tiene una sede asignada.');
    }
    await ensureCampusActive(actor.campusId);
    if (teacherUid.isEmpty || courseId.isEmpty || classroomId.isEmpty || periodId.isEmpty) {
      throw Exception('Complete profesor, curso, aula y ciclo.');
    }
    final selectedDays = _normalizeScheduleDays(days);
    if (selectedDays.isEmpty) throw Exception('Seleccione al menos un día lectivo.');
    final start = _minutesOfDay(startTime);
    final end = _minutesOfDay(endTime);
    if (start == null || end == null || end <= start) {
      throw Exception('El horario no es válido.');
    }
    final normalizedStart = _formatMinutes(start);
    final normalizedEnd = _formatMinutes(end);
    if (start < 7 * 60 || end > 20 * 60 || (start < 13 * 60 && end > 12 * 60)) {
      throw Exception('El horario debe estar entre 07:00 y 20:00 y no puede incluir 12:00–13:00.');
    }

    final profiles = await listUserProfiles(campusId: actor.campusId);
    final teacher = profiles.where((profile) =>
      profile['uid'] == teacherUid &&
      ['declarant', 'declarante'].contains(profile['role']) &&
      profile['active'] == true &&
      profile['campusId'] == actor.campusId &&
      profile['supervisorUid'] == actor.uid,
    ).toList();
    if (teacher.isEmpty) {
      throw Exception('El profesor no está activo, no pertenece a su sede o no está asignado a su usuario como superior.');
    }

    final courses = await listCourses(campusId: actor.campusId);
    final course = courses.where((item) => item['id'] == courseId).toList();
    if (course.isEmpty) throw Exception('El curso no pertenece a la sede del superior.');
    final rooms = await listClassrooms(campusId: actor.campusId);
    final room = rooms.where((item) => item['id'] == classroomId).toList();
    if (room.isEmpty) throw Exception('El aula no pertenece a la sede del superior.');
    final periods = await listPeriods();
    final period = periods.where((item) =>
      (item['id'] ?? item['periodId']) == periodId && item['active'] == true,
    ).toList();
    if (period.isEmpty) throw Exception('El ciclo seleccionado no está activo.');

    final existing = await _loadAssignmentsForCampus(actor.campusId);
    final specialRequests = await _loadSpecialRequestsForCampus(actor.campusId);
    for (final day in selectedDays) {
      await _ensureLegacyRoomAvailability(
        actor: actor,
        campusId: actor.campusId,
        classroomId: classroomId,
        periodId: periodId,
        day: day,
        start: start,
        end: end,
        ownerUid: teacherUid,
      );

      var teacherDailyMinutes = end - start;
      for (final item in existing.where((item) =>
        !['REJECTED', 'CANCELLED'].contains(item['status']) &&
        item['periodId'] == periodId &&
        _scheduleDaysForRecord(item).contains(day) &&
        item['teacherUid'] == teacherUid,
      )) {
        final a = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
        final b = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
        if (b > a) teacherDailyMinutes += b - a;
        if (start < b && a < end) {
          throw Exception('El profesor ya tiene otra asignación en $day en ese horario.');
        }
      }
      for (final item in specialRequests.where((item) =>
        ['PENDING_APPROVAL', 'APPROVED'].contains(item['status']) &&
        item['periodId'] == periodId &&
        _scheduleDaysForRecord(item).contains(day) &&
        (item['classroomId'] == classroomId || item['ownerUid'] == teacherUid),
      )) {
        final a = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
        final b = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
        if (item['ownerUid'] == teacherUid && b > a) teacherDailyMinutes += b - a;
        if (start < b && a < end) {
          throw Exception(item['classroomId'] == classroomId
            ? 'El aula tiene una solicitud especial pendiente o aprobada el $day.'
            : 'El profesor tiene una actividad especial el $day en ese horario.');
        }
      }
      if (teacherDailyMinutes > 600) {
        throw Exception('El profesor no puede superar 10 horas entre cursos y actividades el $day.');
      }

      for (final item in existing.where((item) =>
        !['REJECTED', 'CANCELLED'].contains(item['status']) &&
        item['periodId'] == periodId &&
        _scheduleDaysForRecord(item).contains(day),
      )) {
        final otherStart = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
        final otherEnd = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
        if (start < otherEnd && otherStart < end && item['classroomId'] == classroomId) {
          throw Exception('El aula ya tiene una asignación pendiente o aceptada el $day en ese horario.');
        }
      }


    }

    final now = DateTime.now().toIso8601String();
    final id = 'asig-${DateTime.now().microsecondsSinceEpoch}';
    final data = <String, dynamic>{
      'id': id,
      'campusId': actor.campusId,
      'campusName': actor.campusName,
      'teacherUid': teacherUid,
      'teacherName': (teacher.first['name'] ?? '').toString(),
      'courseId': courseId,
      'courseCode': course.first['code'],
      'courseName': course.first['name'],
      'classroomId': classroomId,
      'classroomName': room.first['name'],
      'periodId': periodId,
      'periodName': period.first['name'],
      'day': selectedDays.first, // Compatibilidad con asignaciones anteriores.
      'days': selectedDays,
      'startTime': normalizedStart,
      'endTime': normalizedEnd,
      'group': group.trim(),
      'notes': notes.trim(),
      'status': 'PENDING_ACCEPTANCE',
      'createdByUid': actor.uid,
      'createdByName': actor.name,
      'createdAt': now,
      'updatedAt': now,
      'decisionReason': '',
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localAssignmentsKey);
      final all = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      all.add(data);
      await prefs.setString(_localAssignmentsKey, jsonEncode(all));
    } else {
      await _firestore.collection('teachingAssignments').doc(id).set(data);
    }
  }

  /// Permite al profesor aceptar o rechazar una asignación recibida.
  /// Solo el propietario puede decidir y el rechazo requiere una justificación.
  /// Registra la decisión sin permitir cambiar los datos académicos asignados.
  Future<void> decideTeachingAssignment({required AppUser teacher, required String assignmentId, required bool accept, String reason = ''}) async {
    if (teacher.role != UserRole.declarant) throw Exception('Esta acción corresponde al profesor.');
    if (!accept && reason.trim().isEmpty) throw Exception('Indique el motivo del rechazo.');
    final items = await listTeachingAssignments(teacher);
    final matches = items.where((e) => e['id'] == assignmentId && e['teacherUid'] == teacher.uid && e['status'] == 'PENDING_ACCEPTANCE').toList();
    if (matches.isEmpty) throw Exception('La asignación no está pendiente o no pertenece a su usuario.');
    final data = <String, dynamic>{'status': accept ? 'ACCEPTED' : 'REJECTED', 'decisionReason': reason.trim(), 'decidedAt': DateTime.now().toIso8601String(), 'updatedAt': DateTime.now().toIso8601String()};
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localAssignmentsKey);
      final all = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      final index = all.indexWhere((e) => e['id'] == assignmentId);
      if (index < 0) throw Exception('No se encontró la asignación.');
      all[index].addAll(data);
      await prefs.setString(_localAssignmentsKey, jsonEncode(all));
    } else {
      await _firestore.collection('teachingAssignments').doc(assignmentId).update(data);
    }
  }

  /// Consulta las solicitudes especiales de aulas de la sede del usuario.
  /// El profesor ve las propias y los superiores gestionan las de su sede.
  /// Devuelve solicitudes independientes de las asignaciones académicas.
  Future<List<Map<String, dynamic>>> listSpecialClassroomRequests(AppUser user) async {
    List<Map<String, dynamic>> items;
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localSpecialRequestsKey);
      items = raw == null ? <Map<String, dynamic>>[] : (jsonDecode(raw) as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } else {
      Query<Map<String, dynamic>> query = _firestore.collection('specialClassroomRequests').where('campusId', isEqualTo: user.campusId);
      if (user.role == UserRole.declarant) query = query.where('ownerUid', isEqualTo: user.uid);
      final snapshot = await query.get();
      items = snapshot.docs.map((d) => <String, dynamic>{'id': d.id, ...d.data()}).toList();
    }
    items = items.where((e) => user.role == UserRole.admin || user.role == UserRole.supervisor || user.role == UserRole.hr || (e['ownerUid'] == user.uid && e['campusId'] == user.campusId)).toList();
    items.sort((a,b) => (b['createdAt'] ?? '').toString().compareTo((a['createdAt'] ?? '').toString()));
    return items;
  }

  /// Consulta reservas especiales visibles en la agenda compartida de la sede.
  /// Solo incluye solicitudes que bloquean un espacio: pendientes o aprobadas.
  /// Se utiliza para que el horario de cada aula muestre actividades de otros profesores.
  Future<List<Map<String, dynamic>>> listCampusSpecialClassroomRequests(AppUser user, {String? campusId}) async {
    final targetCampus = (campusId ?? user.campusId).trim();
    if (targetCampus.isEmpty || (user.role != UserRole.admin && targetCampus != user.campusId)) return <Map<String, dynamic>>[];
    final items = await _loadSpecialRequestsForCampus(targetCampus);
    return items.where((e) => ['PENDING_APPROVAL','APPROVED'].contains(e['status'])).toList();
  }

  /// Registra una solicitud independiente para utilizar un aula en una actividad.
  /// Comprueba la sede, el aula, el horario y los conflictos con asignaciones vigentes.
  /// La solicitud queda pendiente de autorización del superior de la sede.
  Future<void> createSpecialClassroomRequest({
    required AppUser owner,
    required String classroomId,
    required String periodId,
    required List<String> days,
    required String startTime,
    required String endTime,
    required String activity,
    String notes = '',
  }) async {
    if (owner.role != UserRole.declarant) {
      throw Exception('Solo el profesor puede solicitar un aula para una actividad especial.');
    }
    final selectedDays = _normalizeScheduleDays(days);
    if (selectedDays.isEmpty) throw Exception('Seleccione al menos un día lectivo.');
    final start = _minutesOfDay(startTime);
    final end = _minutesOfDay(endTime);
    if (start == null || end == null || end <= start) throw Exception('El horario no es válido.');
    final normalizedStart = _formatMinutes(start);
    final normalizedEnd = _formatMinutes(end);
    if (start < 7 * 60 || end > 20 * 60 || (start < 13 * 60 && end > 12 * 60)) {
      throw Exception('El horario debe estar entre 07:00 y 20:00 y no puede incluir 12:00–13:00.');
    }
    const allowedActivities = <String>{
      'Reunión',
      'Tutoría',
      'Examen especial',
      'Actividad académica',
      'Capacitación',
      'Otra actividad institucional',
    };
    if (!allowedActivities.contains(activity.trim())) {
      throw Exception('Seleccione un tipo de actividad de la lista.');
    }
    await ensureCampusActive(owner.campusId);
    final room = (await listClassrooms(campusId: owner.campusId))
      .where((item) => item['id'] == classroomId).toList();
    if (room.isEmpty) throw Exception('Seleccione un aula activa de su sede.');
    final selectedPeriods = (await listPeriods(acceptingOnly: true))
      .where((item) => (item['id'] ?? item['periodId']) == periodId).toList();
    if (selectedPeriods.isEmpty) throw Exception('Seleccione un ciclo académico activo.');

    final assignments = await _loadAssignmentsForCampus(owner.campusId);
    final existingSpecial = await _loadSpecialRequestsForCampus(owner.campusId);
    for (final day in selectedDays) {
      await _ensureLegacyRoomAvailability(
        actor: owner,
        campusId: owner.campusId,
        classroomId: classroomId,
        periodId: periodId,
        day: day,
        start: start,
        end: end,
        ownerUid: owner.uid,
      );
      var teacherDailyMinutes = end - start;
      for (final item in assignments.where((item) =>
        !['REJECTED', 'CANCELLED'].contains(item['status']) &&
        item['periodId'] == periodId &&
        _scheduleDaysForRecord(item).contains(day) &&
        (item['classroomId'] == classroomId || item['teacherUid'] == owner.uid),
      )) {
        final a = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
        final b = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
        if (item['teacherUid'] == owner.uid && b > a) teacherDailyMinutes += b - a;
        if (start < b && a < end) {
          throw Exception(item['classroomId'] == classroomId
            ? 'El aula ya está ocupada por un curso el $day en ese horario.'
            : 'Usted ya tiene un curso asignado el $day en ese horario.');
        }
      }
      for (final item in existingSpecial.where((item) =>
        ['PENDING_APPROVAL', 'APPROVED'].contains(item['status']) &&
        item['periodId'] == periodId &&
        _scheduleDaysForRecord(item).contains(day) &&
        (item['classroomId'] == classroomId || item['ownerUid'] == owner.uid),
      )) {
        final a = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
        final b = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
        if (item['ownerUid'] == owner.uid && b > a) teacherDailyMinutes += b - a;
        if (start < b && a < end) {
          throw Exception(item['classroomId'] == classroomId
            ? 'Ya existe otra solicitud especial para esa aula el $day.'
            : 'Usted ya tiene otra actividad especial el $day en ese horario.');
        }
      }
      if (teacherDailyMinutes > 600) {
        throw Exception('No puede superar 10 horas entre cursos y actividades el $day.');
      }
    }

    final id = 'solaula-${DateTime.now().microsecondsSinceEpoch}';
    final now = DateTime.now().toIso8601String();
    final data = <String, dynamic>{
      'id': id,
      'campusId': owner.campusId,
      'campusName': owner.campusName,
      'ownerUid': owner.uid,
      'ownerName': owner.name,
      'ownerIdentification': owner.identification,
      'supervisorUid': owner.supervisorUid,
      'classroomId': classroomId,
      'classroomName': room.first['name'],
      'periodId': periodId,
      'periodName': selectedPeriods.first['name'] ?? '',
      'day': selectedDays.first, // Compatibilidad con solicitudes de un solo día.
      'days': selectedDays,
      'startTime': normalizedStart,
      'endTime': normalizedEnd,
      'activity': activity.trim(),
      'notes': notes.trim(),
      'status': 'PENDING_APPROVAL',
      'createdAt': now,
      'updatedAt': now,
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localSpecialRequestsKey);
      final all = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      all.add(data);
      await prefs.setString(_localSpecialRequestsKey, jsonEncode(all));
    } else {
      await _firestore.collection('specialClassroomRequests').doc(id).set(data);
    }
  }

  /// Aprueba o rechaza una solicitud especial de aula.
  /// Solo el superior de la misma sede puede resolverla y debe justificar rechazos.
  /// La aprobación vuelve a comprobar que el aula continúe disponible.
  Future<void> decideSpecialClassroomRequest({required AppUser actor, required String requestId, required bool approve, String reason = ''}) async {
    if (actor.role != UserRole.supervisor) throw Exception('Solo el superior jerárquico puede resolver solicitudes.');
    if (!approve && reason.trim().isEmpty) throw Exception('Indique el motivo del rechazo.');
    final items = await listSpecialClassroomRequests(actor);
    final matches = items.where((item) =>
      item['id'] == requestId &&
      item['campusId'] == actor.campusId &&
      item['status'] == 'PENDING_APPROVAL',
    ).toList();
    if (matches.isEmpty) throw Exception('La solicitud no está pendiente o no pertenece a su sede.');
    final item = matches.first;
    final selectedDays = _scheduleDaysForRecord(item);
    if (approve) {
      final assignments = await _loadAssignmentsForCampus(actor.campusId);
      final a = _minutesOfDay((item['startTime'] ?? '').toString()) ?? 0;
      final b = _minutesOfDay((item['endTime'] ?? '').toString()) ?? 0;
      for (final day in selectedDays) {
        await _ensureLegacyRoomAvailability(
          actor: actor,
          campusId: actor.campusId,
          classroomId: (item['classroomId'] ?? '').toString(),
          periodId: (item['periodId'] ?? '').toString(),
          day: day,
          start: a,
          end: b,
          ownerUid: (item['ownerUid'] ?? '').toString(),
        );
        for (final other in assignments.where((entry) =>
          !['REJECTED', 'CANCELLED'].contains(entry['status']) &&
          entry['periodId'] == item['periodId'] &&
          _scheduleDaysForRecord(entry).contains(day) &&
          (entry['classroomId'] == item['classroomId'] || entry['teacherUid'] == item['ownerUid']),
        )) {
          final x = _minutesOfDay((other['startTime'] ?? '').toString()) ?? 0;
          final y = _minutesOfDay((other['endTime'] ?? '').toString()) ?? 0;
          if (a < y && x < b) {
            throw Exception(other['classroomId'] == item['classroomId']
              ? 'El aula ya no está disponible el $day.'
              : 'El profesor tiene otra asignación el $day en ese horario.');
          }
        }
      }
      final otherRequests = await _loadSpecialRequestsForCampus(actor.campusId);
      for (final day in selectedDays) {
        for (final other in otherRequests.where((entry) =>
          entry['id'] != requestId &&
          ['PENDING_APPROVAL', 'APPROVED'].contains(entry['status']) &&
          entry['periodId'] == item['periodId'] &&
          _scheduleDaysForRecord(entry).contains(day) &&
          (entry['classroomId'] == item['classroomId'] || entry['ownerUid'] == item['ownerUid']),
        )) {
          final x = _minutesOfDay((other['startTime'] ?? '').toString()) ?? 0;
          final y = _minutesOfDay((other['endTime'] ?? '').toString()) ?? 0;
          if (a < y && x < b) {
            throw Exception(other['classroomId'] == item['classroomId']
              ? 'Existe otra solicitud especial que ocupa esa aula el $day.'
              : 'El profesor ya tiene otra actividad especial el $day.');
          }
        }
      }
    }
    final updates = <String, dynamic>{
      'status': approve ? 'APPROVED' : 'REJECTED',
      'decisionReason': reason.trim(),
      'decidedByUid': actor.uid,
      'decidedByName': actor.name,
      'decidedAt': DateTime.now().toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
    };
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localSpecialRequestsKey);
      final all = raw == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(raw) as List).whereType<Map>().map((entry) => Map<String, dynamic>.from(entry)).toList();
      final index = all.indexWhere((entry) => entry['id'] == requestId);
      if (index < 0) throw Exception('No se encontró la solicitud.');
      all[index].addAll(updates);
      await prefs.setString(_localSpecialRequestsKey, jsonEncode(all));
    } else {
      await _firestore.collection('specialClassroomRequests').doc(requestId).update(updates);
    }
  }

  /// Comprueba las reservas heredadas usando el índice público y seguro de disponibilidad.
  /// Consulta solicitudes privadas solo con los filtros que permiten las reglas del rol.
  /// Evita el permission-denied que ocurría al consultar toda la colección classroomRequests.
  Future<void> _ensureLegacyRoomAvailability({
    required AppUser actor,
    required String campusId,
    required String classroomId,
    required String periodId,
    required String day,
    required int start,
    required int end,
    String? ownerUid,
  }) async {
    final availability = await listClassroomAvailability(
      campusId: campusId,
      classroomId: classroomId,
    );
    for (final reservation in availability.where((entry) =>
      ['PENDIENTE', 'APROBADA'].contains(entry['status']),
    )) {
      if (_effectivePeriodId(reservation) != periodId) continue;
      for (final slot in _slotsFromDynamic(reservation['weeklyHours'])) {
        if (slot['day'] != day) continue;
        final a = _minutesOfDay(slot['startTime'] ?? '') ?? 0;
        final b = _minutesOfDay(slot['endTime'] ?? '') ?? 0;
        if (start < b && a < end) {
          throw Exception('El aula tiene una reserva existente el $day de ${slot['startTime']} a ${slot['endTime']}.');
        }
      }
    }

    if (ownerUid != null && ownerUid.isNotEmpty) {
      final ownerRequests = await _loadLegacyRequestsForActor(
        actor: actor,
        campusId: campusId,
        ownerUid: ownerUid,
      );
      for (final request in ownerRequests.where((entry) =>
        entry['ownerUid'] == ownerUid &&
        ['PENDIENTE', 'APROBADA'].contains(entry['status']),
      )) {
        if (_effectivePeriodId(request) != periodId) continue;
        for (final slot in _slotsFromDynamic(request['weeklyHours'])) {
          if (slot['day'] != day) continue;
          final a = _minutesOfDay(slot['startTime'] ?? '') ?? 0;
          final b = _minutesOfDay(slot['endTime'] ?? '') ?? 0;
          if (start < b && a < end) {
            throw Exception('El profesor ya tiene una declaración en ese horario el $day.');
          }
        }
      }
    }

    final blocks = await listClassroomScheduleBlocks(campusId: campusId, classroomId: classroomId);
    for (final block in blocks.where((entry) => entry['active'] == true && entry['periodId'] == periodId && entry['day'] == day)) {
      final a = _minutesOfDay((block['startTime'] ?? '').toString()) ?? 0;
      final b = _minutesOfDay((block['endTime'] ?? '').toString()) ?? 0;
      if (start < b && a < end) {
        throw Exception('El aula tiene un bloqueo administrativo el $day de ${block['startTime']} a ${block['endTime']}.');
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadLegacyRequestsForActor({
    required AppUser actor,
    required String campusId,
    required String ownerUid,
  }) async {
    if (!useFirebase) {
      final all = await _loadAllClassroomRequests(campusId: campusId);
      return all.where((entry) => entry['ownerUid'] == ownerUid).toList();
    }
    Query<Map<String, dynamic>> query = _firestore.collection('classroomRequests')
      .where('campusId', isEqualTo: campusId);
    if (actor.role == UserRole.supervisor) {
      query = query.where('supervisorUid', isEqualTo: actor.uid);
    } else if (actor.role == UserRole.declarant) {
      query = query.where('ownerUid', isEqualTo: actor.uid);
    } else if (actor.role != UserRole.hr && actor.role != UserRole.admin) {
      return <Map<String, dynamic>>[];
    }
    try {
      final snapshot = await query.get();
      return snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .where((entry) => entry['ownerUid'] == ownerUid)
        .toList();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception(
          'Firestore no permitió consultar las reservas históricas propias del profesor. '
          'Se consultó classroomRequests con campusId y el filtro de propietario o superior correspondiente. '
          'Verifique campusId, supervisorUid y las reglas publicadas.',
        );
      }
      rethrow;
    }
  }

  List<String> _normalizeScheduleDays(Iterable<String> values) {
    const days = <String>['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
    final requested = values.map((value) => value.trim()).toSet();
    return days.where(requested.contains).toList();
  }

  List<String> _scheduleDaysForRecord(Map<String, dynamic> item) {
    final storedDays = item['days'];
    if (storedDays is List && storedDays.isNotEmpty) {
      return _normalizeScheduleDays(storedDays.map((value) => value.toString()));
    }
    final legacyDay = (item['day'] ?? '').toString();
    return _normalizeScheduleDays(<String>[legacyDay]);
  }

  List<Map<String, String>> _slotsFromDynamic(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((item) => item.map((key, value) => MapEntry(key.toString(), value.toString())))
      .toList();

  Future<List<Map<String, dynamic>>> _loadSpecialRequestsForCampus(String campusId) async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance(); final raw = prefs.getString(_localSpecialRequestsKey);
      return raw == null ? <Map<String,dynamic>>[] : (jsonDecode(raw) as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).where((e) => e['campusId'] == campusId).toList();
    }
    try {
      final snapshot = await _firestore.collection('specialClassroomRequests').where('campusId', isEqualTo: campusId).get();
      return snapshot.docs.map((d) => <String,dynamic>{'id': d.id, ...d.data()}).toList();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception('Firestore no permitió consultar las solicitudes especiales de la sede. Verifique que el perfil esté activo y que campusId coincida con los documentos.');
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _loadAssignmentsForCampus(String campusId) async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance(); final raw = prefs.getString(_localAssignmentsKey);
      return raw == null ? <Map<String,dynamic>>[] : (jsonDecode(raw) as List).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).where((e) => e['campusId'] == campusId).toList();
    }
    try {
      final snapshot = await _firestore.collection('teachingAssignments').where('campusId', isEqualTo: campusId).get();
      return snapshot.docs.map((d) => <String,dynamic>{'id': d.id, ...d.data()}).toList();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw Exception('Firestore no permitió consultar las asignaciones académicas de la sede. Verifique el rol y campusId del perfil superior.');
      }
      rethrow;
    }
  }

  String _formatMinutes(int value) => '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';

  int? _minutesOfDay(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]), minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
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
