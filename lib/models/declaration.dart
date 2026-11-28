/// Representa un intervalo horario de un nombramiento.
/// Guarda el día, la hora inicial, la hora final y la institución correspondiente.
/// Permite validar y mostrar cada bloque de la declaración.
class ScheduleBlock {
  /// Crea una instancia de ScheduleBlock.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const ScheduleBlock({
    required this.day,
    required this.startTime,
    required this.endTime,
    this.institution = '',
  });

  final String day;
  final String startTime;
  final String endTime;
  final String institution;

  /// Convierte el modelo en un mapa de datos persistibles.
  /// Incluye los campos que deben guardarse en la fuente de datos.
  /// Devuelve la estructura utilizada por Firestore o el almacenamiento local.
  Map<String, dynamic> toMap() => {
        'day': day,
        'startTime': startTime,
        'endTime': endTime,
        'institution': institution,
      };

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
  factory ScheduleBlock.fromMap(Map<String, dynamic> map) => ScheduleBlock(
        day: (map['day'] ?? 'Lunes').toString(),
        startTime: (map['startTime'] ?? '08:00').toString(),
        endTime: (map['endTime'] ?? '09:00').toString(),
        institution: (map['institution'] ?? '').toString(),
      );
}

/// Representa un nombramiento incluido en una declaración.
/// Agrupa lugar de trabajo, cargo, jornada, vigencia y bloques horarios.
/// Permite validar los compromisos del profesor durante un período.
class Appointment {
  /// Crea una instancia de Appointment.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const Appointment({
    required this.workplace,
    required this.position,
    required this.expectedWeeklyHours,
    required this.validFrom,
    required this.validTo,
    this.isExternal = false,
    this.blocks = const [],
    this.classroomId = '',
    this.courseId = '',
    this.courseCode = '',
    this.courseName = '',
    this.group = '',
  });

  final String workplace;
  final String position;
  final double expectedWeeklyHours;
  final String validFrom;
  final String validTo;
  final bool isExternal;
  final List<ScheduleBlock> blocks;
  final String classroomId;
  final String courseId;
  final String courseCode;
  final String courseName;
  final String group;

  /// Convierte el modelo en un mapa de datos persistibles.
  /// Incluye los campos que deben guardarse en la fuente de datos.
  /// Devuelve la estructura utilizada por Firestore o el almacenamiento local.
  Map<String, dynamic> toMap() => {
        'workplace': workplace,
        'position': position,
        'expectedWeeklyHours': expectedWeeklyHours,
        'validFrom': validFrom,
        'validTo': validTo,
        'isExternal': isExternal,
        'classroomId': classroomId,
        if (courseId.isNotEmpty) 'courseId': courseId,
        if (courseCode.isNotEmpty) 'courseCode': courseCode,
        if (courseName.isNotEmpty) 'courseName': courseName,
        if (group.isNotEmpty) 'group': group,
        'blocks': blocks.map((block) => block.toMap()).toList(),
      };

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
  factory Appointment.fromMap(Map<String, dynamic> map) => Appointment(
        workplace: (map['workplace'] ?? '').toString(),
        position: (map['position'] ?? '').toString(),
        expectedWeeklyHours:
            (map['expectedWeeklyHours'] as num?)?.toDouble() ?? 0,
        validFrom: (map['validFrom'] ?? '').toString(),
        validTo: (map['validTo'] ?? '').toString(),
        isExternal: map['isExternal'] == true,
        classroomId: (map['classroomId'] ?? '').toString(),
        courseId: (map['courseId'] ?? '').toString(),
        courseCode: (map['courseCode'] ?? '').toString(),
        courseName: (map['courseName'] ?? '').toString(),
        group: (map['group'] ?? '').toString(),
        blocks: ((map['blocks'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => ScheduleBlock.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList(),
      );
}

/// Representa una firma asociada a una versión de la declaración.
/// Guarda quién firmó, cuándo firmó, el tipo de firma y su huella.
/// Permite identificar el contenido que confirmó cada persona.
class SignatureRecord {
  /// Crea una instancia de SignatureRecord.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const SignatureRecord({
    required this.uid,
    required this.name,
    required this.dateTime,
    required this.version,
    required this.signatureId,
    required this.hash,
    required this.kind,
  });

  final String uid;
  final String name;
  final String dateTime;
  final int version;
  final String signatureId;
  final String hash;
  final String kind;

  /// Convierte el modelo en un mapa de datos persistibles.
  /// Incluye los campos que deben guardarse en la fuente de datos.
  /// Devuelve la estructura utilizada por Firestore o el almacenamiento local.
  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'dateTime': dateTime,
        'version': version,
        'signatureId': signatureId,
        'hash': hash,
        'kind': kind,
      };

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
  factory SignatureRecord.fromMap(Map<String, dynamic> map) =>
      SignatureRecord(
        uid: (map['uid'] ?? '').toString(),
        name: (map['name'] ?? '').toString(),
        dateTime: (map['dateTime'] ?? '').toString(),
        version: (map['version'] as num?)?.toInt() ?? 1,
        signatureId: (map['signatureId'] ?? '').toString(),
        hash: (map['hash'] ?? '').toString(),
        kind: (map['kind'] ?? '').toString(),
      );
}

/// Representa un evento del historial de una declaración.
/// Registra el actor, la fecha, la versión y la transición realizada.
/// Permite consultar la trazabilidad del trámite.
class AuditEvent {
  /// Crea una instancia de AuditEvent.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const AuditEvent({
    required this.event,
    required this.userId,
    required this.userName,
    required this.dateTime,
    required this.version,
    required this.previousState,
    required this.newState,
    this.observation = '',
  });

  final String event;
  final String userId;
  final String userName;
  final String dateTime;
  final int version;
  final String previousState;
  final String newState;
  final String observation;

  /// Convierte el modelo en un mapa de datos persistibles.
  /// Incluye los campos que deben guardarse en la fuente de datos.
  /// Devuelve la estructura utilizada por Firestore o el almacenamiento local.
  Map<String, dynamic> toMap() => {
        'event': event,
        'userId': userId,
        'userName': userName,
        'dateTime': dateTime,
        'version': version,
        'previousState': previousState,
        'newState': newState,
        'observation': observation,
      };

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
  factory AuditEvent.fromMap(Map<String, dynamic> map) => AuditEvent(
        event: (map['event'] ?? '').toString(),
        userId: (map['userId'] ?? '').toString(),
        userName: (map['userName'] ?? '').toString(),
        dateTime: (map['dateTime'] ?? '').toString(),
        version: (map['version'] as num?)?.toInt() ?? 1,
        previousState: (map['previousState'] ?? '').toString(),
        newState: (map['newState'] ?? '').toString(),
        observation: (map['observation'] ?? '').toString(),
      );
}

/// Representa una declaración jurada de horario y jornada.
/// Agrupa los datos personales, nombramientos, firmas, estados e historial.
/// Sirve como modelo principal para el flujo de trabajo.
class Declaration {
  /// Crea una instancia de Declaration.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const Declaration({
    required this.id,
    required this.ownerUid,
    required this.ownerName,
    required this.identification,
    required this.phone,
    required this.email,
    required this.unit,
    required this.period,
    this.periodId = '',
    required this.state,
    required this.version,
    required this.createdAt,
    required this.updatedAt,
    required this.currentResponsible,
    required this.appointments,
    required this.observations,
    this.supervisorUid = '',
    this.campusId = '',
    this.returnObservation = '',
    this.signatures = const [],
    this.events = const [],
    this.versionHistory = const [],
  });

  final String id;
  final String ownerUid;
  final String ownerName;
  final String identification;
  final String phone;
  final String email;
  final String unit;
  final String period;
  final String periodId;
  final String state;
  final int version;
  final String createdAt;
  final String updatedAt;
  final String currentResponsible;
  final String supervisorUid;
  final String campusId;
  final String observations;
  final String returnObservation;
  final List<Appointment> appointments;
  final List<SignatureRecord> signatures;
  final List<AuditEvent> events;
  final List<Map<String, dynamic>> versionHistory;

  /// Identifica declaraciones creadas originalmente por el superior.
  /// El evento se conserva durante la aceptación, firma y versionado del trámite.
  /// Permite mantener bloqueados los cursos, aulas y horarios asignados.
  bool get isSupervisorAssigned => events.any((event) =>
      event.event == 'Declaración asignada por el superior' ||
      event.event == 'Asignación aceptada por el profesor');

  /// Convierte el modelo en un mapa de datos persistibles.
  /// Incluye los campos que deben guardarse en la fuente de datos.
  /// Devuelve la estructura utilizada por Firestore o el almacenamiento local.
  Map<String, dynamic> toMap() => {
        'id': id,
        'ownerUid': ownerUid,
        'ownerName': ownerName,
        'identification': identification,
        'phone': phone,
        'email': email,
        'unit': unit,
        'period': period,
        'periodId': periodId,
        'state': state,
        'version': version,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'currentResponsible': currentResponsible,
        'supervisorUid': supervisorUid,
        'campusId': campusId,
        'observations': observations,
        'returnObservation': returnObservation,
        'appointments': appointments.map((item) => item.toMap()).toList(),
        'signatures': signatures.map((item) => item.toMap()).toList(),
        'events': events.map((item) => item.toMap()).toList(),
        'versionHistory': versionHistory,
      };

  /// Construye el modelo a partir de un mapa de datos guardados.
  /// Convierte los valores recibidos a los tipos que utiliza la aplicación.
  /// Devuelve una instancia lista para el resto de las capas.
  factory Declaration.fromMap(Map<String, dynamic> map) => Declaration(
        id: (map['id'] ?? '').toString(),
        ownerUid: (map['ownerUid'] ?? '').toString(),
        ownerName: (map['ownerName'] ?? '').toString(),
        identification: (map['identification'] ?? '').toString(),
        phone: (map['phone'] ?? '').toString(),
        email: (map['email'] ?? '').toString(),
        unit: (map['unit'] ?? '').toString(),
        period: (map['period'] ?? '').toString(),
        periodId: (map['periodId'] ?? '').toString(),
        state: (map['state'] ?? 'BORRADOR').toString(),
        version: (map['version'] as num?)?.toInt() ?? 1,
        createdAt: (map['createdAt'] ?? '').toString(),
        updatedAt: (map['updatedAt'] ?? '').toString(),
        currentResponsible: (map['currentResponsible'] ?? '').toString(),
        supervisorUid: (map['supervisorUid'] ?? '').toString(),
        campusId: (map['campusId'] ?? '').toString(),
        observations: (map['observations'] ?? '').toString(),
        returnObservation: (map['returnObservation'] ?? '').toString(),
        appointments: ((map['appointments'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => Appointment.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList(),
        signatures: ((map['signatures'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => SignatureRecord.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList(),
        events: ((map['events'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => AuditEvent.fromMap(
                  Map<String, dynamic>.from(item),
                ))
            .toList(),
        versionHistory: ((map['versionHistory'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
      );

  /// Crea una copia de la declaración con algunos valores actualizados.
  /// Conserva los campos que no se reemplazan en la operación.
  /// Permite cambiar datos sin modificar directamente el objeto original.
  Declaration copyWith({
    String? ownerUid,
    String? ownerName,
    String? identification,
    String? phone,
    String? email,
    String? unit,
    String? period,
    String? periodId,
    String? state,
    int? version,
    String? updatedAt,
    String? currentResponsible,
    String? supervisorUid,
    String? campusId,
    String? observations,
    String? returnObservation,
    List<Appointment>? appointments,
    List<SignatureRecord>? signatures,
    List<AuditEvent>? events,
    List<Map<String, dynamic>>? versionHistory,
  }) =>
      Declaration(
        id: id,
        ownerUid: ownerUid ?? this.ownerUid,
        ownerName: ownerName ?? this.ownerName,
        identification: identification ?? this.identification,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        unit: unit ?? this.unit,
        period: period ?? this.period,
        periodId: periodId ?? this.periodId,
        state: state ?? this.state,
        version: version ?? this.version,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        currentResponsible: currentResponsible ?? this.currentResponsible,
        supervisorUid: supervisorUid ?? this.supervisorUid,
        campusId: campusId ?? this.campusId,
        observations: observations ?? this.observations,
        returnObservation: returnObservation ?? this.returnObservation,
        appointments: appointments ?? this.appointments,
        signatures: signatures ?? this.signatures,
        events: events ?? this.events,
        versionHistory: versionHistory ?? this.versionHistory,
      );
}
