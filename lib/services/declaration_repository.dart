import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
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

  /// Lista las unidades académicas y administrativas disponibles.
  Future<List<String>> listUnits() async {
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_localUnitsKey) ?? <String>[];
      final units = <String>{'Sede del Sur', ...saved}.toList()..sort();
      return units;
    }
    final snapshot = await _firestore.collection('units').get();
    final units = snapshot.docs.map((doc) => (doc.data()['name'] ?? '').toString()).where((name) => name.isNotEmpty).toSet().toList()..sort();
    if (!units.contains('Sede del Sur')) units.insert(0, 'Sede del Sur');
    return units;
  }

  /// Agrega una unidad al catálogo; solo administración puede hacerlo.
  Future<void> addUnit(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw Exception('Digite el nombre de la unidad.');
    if (!useFirebase) {
      final prefs = await SharedPreferences.getInstance();
      final units = prefs.getStringList(_localUnitsKey) ?? <String>[];
      if (!units.any((item) => item.toLowerCase() == cleanName.toLowerCase())) units.add(cleanName);
      await prefs.setStringList(_localUnitsKey, units);
      return;
    }
    final id = cleanName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
    await _firestore.collection('units').doc(id).set({'name': cleanName, 'createdAt': DateTime.now().toIso8601String()});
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

  /// Actualiza el rol, la unidad y el superior asignado de un perfil existente.
  Future<void> updateUserProfile({
    required String uid,
    required String role,
    required String unit,
    required String supervisorUid,
  }) async {
    if (!useFirebase) {
      throw Exception('La gestión real de perfiles requiere configurar Firebase.');
    }
    await _firestore.collection('users').doc(uid).update({
      'role': role,
      'unit': unit.trim(),
      'supervisorUid': supervisorUid.trim(),
    });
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
