import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/declaration_repository.dart';

/// Muestra el horario semanal personal del profesor.
/// Filtra los nombramientos según el período académico seleccionado.
/// Permite distinguir los bloques declarados y los espacios libres.
class PersonalSchedulePanel extends StatefulWidget {
  /// Crea una instancia de PersonalSchedulePanel.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const PersonalSchedulePanel({
    super.key,
    required this.repository,
    required this.declarations,
    required this.currentUser,
  });

  final DeclarationRepository repository;
  final List<Declaration> declarations;
  final AppUser currentUser;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<PersonalSchedulePanel> createState() => _PersonalSchedulePanelState();
}

/// Controla el período elegido y la tabla del horario personal.
/// Carga las declaraciones y calcula el contenido de cada franja.
/// Actualiza el horario cuando cambia el período.
class _PersonalSchedulePanelState extends State<PersonalSchedulePanel> {
  late final Future<List<Map<String, dynamic>>> _periodsFuture;
  String _selectedPeriodId = '';
  String _selectedPeriodName = '';
  late Future<List<Map<String, dynamic>>> _requestsFuture;
  static const List<String> _days = [
    'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'
  ];

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _periodsFuture = widget.repository.listPeriods();
    _requestsFuture = _loadPersonalScheduleRequests();
    _loadDefaultPeriod();
  }

  /// Actualiza las solicitudes cuando el controlador cambia las declaraciones.
  /// Evita mostrar estados antiguos después de crear o modificar un trámite.
  /// Conserva el período seleccionado y refresca únicamente los datos de reservas.
  @override
  void didUpdateWidget(covariant PersonalSchedulePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.declarations != widget.declarations ||
        oldWidget.currentUser.uid != widget.currentUser.uid) {
      _requestsFuture = _loadPersonalScheduleRequests();
    }
  }

  /// Carga las reservas históricas de declaraciones y las solicitudes especiales propias.
  /// Marca las solicitudes especiales para que la agenda las distinga de los nombramientos.
  /// Devuelve ambos tipos de registros para el período elegido.
  Future<List<Map<String, dynamic>>> _loadPersonalScheduleRequests() async {
    final results = await Future.wait<List<Map<String, dynamic>>>([
      widget.repository.listClassroomRequests(widget.currentUser),
      widget.repository.listSpecialClassroomRequests(widget.currentUser),
    ]);

    final declarationRequests = results[0];
    final specialRequests = results[1].map((request) => <String, dynamic>{
      ...request,
      '_scheduleRecordType': 'SPECIAL',
    }).toList();

    return <Map<String, dynamic>>[
      ...declarationRequests,
      ...specialRequests,
    ];
  }

  /// Gestiona la operación load Default Period.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _loadDefaultPeriod() async {
    try {
      final period = await widget.repository.getActivePeriod();
      if (!mounted) return;
      setState(() {
        _selectedPeriodId = (period['id'] ?? period['periodId'] ?? '').toString();
        _selectedPeriodName = (period['name'] ?? '').toString();
      });
    } catch (_) {
      // El selector permite escoger otro período si no se pudo leer el predeterminado.
    }
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x080E3854),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _periodsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(22),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Text(
                'No se pudieron cargar los períodos académicos: ${snapshot.error}',
                style: const TextStyle(color: AppPalette.danger),
              );
            }
            final periods = snapshot.data ?? const <Map<String, dynamic>>[];
            if (periods.isEmpty) {
              return const Text('No hay períodos registrados para consultar el horario.');
            }
            final match = periods.where((item) =>
                (item['id'] ?? item['periodId'] ?? '').toString() == _selectedPeriodId ||
                (item['name'] ?? '').toString() == _selectedPeriodName).toList();
            final selected = match.isNotEmpty
                ? match.first
                : periods.firstWhere(
                    (item) => item['active'] == true || item['acceptingDeclarations'] == true,
                    orElse: () => periods.first,
                  );
            final selectedId = (selected['id'] ?? selected['periodId'] ?? '').toString();
            final selectedName = (selected['name'] ?? selectedId).toString();
            final startDate = (selected['startDate'] ?? '').toString();
            final endDate = (selected['endDate'] ?? '').toString();
            final declarations = _declarationsForPeriod(selectedId, selectedName);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: AppPalette.primarySoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.calendar_view_week_outlined, color: AppPalette.primary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Mi horario semanal', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppPalette.ink)),
                          SizedBox(height: 3),
                          Text('Seleccione un ciclo para consultar sus nombramientos, bloques y horas liberadas.', style: TextStyle(color: AppPalette.muted, fontSize: 11.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actualizar horario',
                      onPressed: () => setState(() {
                        _requestsFuture = _loadPersonalScheduleRequests();
                      }),
                      icon: const Icon(Icons.refresh_rounded, color: AppPalette.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: periods.any((item) => (item['id'] ?? item['periodId'] ?? '').toString() == selectedId)
                      ? selectedId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Período académico',
                    prefixIcon: Icon(Icons.event_note_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: periods.map((period) {
                    final id = (period['id'] ?? period['periodId'] ?? '').toString();
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text((period['name'] ?? id).toString()),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    final selection = periods.where((item) =>
                        (item['id'] ?? item['periodId'] ?? '').toString() == value).toList();
                    if (selection.isEmpty) return;
                    setState(() {
                      _selectedPeriodId = value;
                      _selectedPeriodName = (selection.first['name'] ?? '').toString();
                    });
                  },
                ),
                const SizedBox(height: 7),
                Text(
                  startDate.isNotEmpty && endDate.isNotEmpty
                      ? 'Vigencia del período: $startDate al $endDate'
                      : 'La vigencia de este período no tiene fechas configuradas.',
                  style: const TextStyle(fontSize: 11.5, color: AppPalette.muted),
                ),
                const SizedBox(height: 16),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _requestsFuture,
                  builder: (context, requestSnapshot) {
                    final loadedRequests = requestSnapshot.data ?? const <Map<String, dynamic>>[];
                    final ownRequests = loadedRequests.where((request) {
                      if (request['_scheduleRecordType'] != 'SPECIAL') return true;
                      return (request['periodId'] ?? '').toString() == selectedId &&
                          ['PENDING_APPROVAL', 'APPROVED'].contains(request['status']);
                    }).toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            _ScheduleLegend(color: AppPalette.scheduleFree, label: 'Libre'),
                            _ScheduleLegend(color: AppPalette.schedulePending, label: 'Pendiente'),
                            _ScheduleLegend(color: AppPalette.scheduleReserved, label: 'Reservado'),
                            _ScheduleLegend(color: AppPalette.scheduleReleased, label: 'Liberado'),
                            _ScheduleLegend(color: AppPalette.scheduleBreak, label: 'Descanso'),
                          ],
                        ),
                        if (requestSnapshot.connectionState == ConnectionState.waiting)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        if (requestSnapshot.hasError)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'No se pudieron actualizar las reservas y solicitudes especiales. Use el botón de actualizar para intentar nuevamente.',
                              style: const TextStyle(color: AppPalette.warning, fontSize: 11),
                            ),
                          ),
                        const SizedBox(height: 12),
                        if (declarations.isEmpty && ownRequests.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('No hay declaraciones de horario para este período. Cree una declaración desde el botón “Nueva declaración”.', style: TextStyle(color: AppPalette.muted, fontSize: 12)),
                          ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: 940,
                            child: _buildTable(declarations, ownRequests),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
      );

  /// Filtra las declaraciones personales por el período seleccionado.
  /// Compara el período de cada trámite con la opción elegida.
  /// Devuelve los nombramientos que forman el horario visible.
  List<Declaration> _declarationsForPeriod(String periodId, String periodName) =>
      widget.declarations.where((declaration) {
        if (declaration.state == 'ANULADA' || declaration.state == 'DEVUELTA') return false;
        if (declaration.periodId.isNotEmpty) return declaration.periodId == periodId;
        return declaration.period == periodName;
      }).toList();

  /// Construye la tabla semanal del profesor para el período elegido.
  /// Organiza los días y las franjas con los bloques declarados.
  /// Devuelve la tabla coloreada según el estado de cada horario.
  Widget _buildTable(
    List<Declaration> declarations,
    List<Map<String, dynamic>> ownRequests,
  ) {
    final rows = <TableRow>[
      TableRow(children: [
        _header('Horario'),
        ..._days.map(_header),
      ]),
    ];
    for (var hour = 7; hour < 20; hour++) {
      rows.add(TableRow(children: [
        _timeCell(hour),
        ..._days.map((day) => _slotCell(declarations, ownRequests, day, hour)),
      ]));
    }
    return Table(
      border: TableBorder.all(color: AppPalette.border, width: 1),
      columnWidths: const {
        0: FixedColumnWidth(122),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
        3: FlexColumnWidth(),
        4: FlexColumnWidth(),
        5: FlexColumnWidth(),
        6: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: rows,
    );
  }

  /// Construye una celda del horario personal.
  /// Determina el color y texto a partir del bloque que ocupa esa franja.
  /// Devuelve el elemento visual que representa el horario.
  Widget _slotCell(
    List<Declaration> declarations,
    List<Map<String, dynamic>> ownRequests,
    String day,
    int hour,
  ) {
    if (hour == 12) {
      return Container(
        height: 45,
        alignment: Alignment.center,
        color: AppPalette.scheduleBreak,
        child: const Text(
          'Descanso',
          style: TextStyle(color: AppPalette.scheduleBreakText, fontSize: 10),
        ),
      );
    }

    final start = hour * 60;
    final end = (hour + 1) * 60;
    final activeEntries = <Map<String, dynamic>>[];
    final releasedEntries = <Map<String, dynamic>>[];

    for (final declaration in declarations) {
      // Cada nombramiento tiene su propia solicitud de aula. No basta con
      // buscar por declaración y aula: una misma declaración puede contener
      // dos cursos en la misma aula, pero en horarios diferentes.
      for (var appointmentIndex = 0;
          appointmentIndex < declaration.appointments.length;
          appointmentIndex++) {
        final appointment = declaration.appointments[appointmentIndex];
        Map<String, dynamic>? matchingRequest;
        if (appointment.classroomId.trim().isNotEmpty) {
          final candidates = ownRequests.where((request) =>
              request['declarationId'] == declaration.id &&
              request['classroomId'] == appointment.classroomId).toList();

          final expectedRequestId =
              'decl-${declaration.id}-v${declaration.version}-a$appointmentIndex';

          // Primero busca el identificador exacto creado para este nombramiento.
          // Esto evita que dos cursos de la misma declaración compartan la reserva.
          final exactRequest = candidates.where((request) =>
              (request['id'] ?? request['requestId'] ?? '').toString() ==
                  expectedRequestId &&
              ((request['declarationVersion'] as num?)?.toInt() == null ||
                  (request['declarationVersion'] as num?)?.toInt() == declaration.version));
          if (exactRequest.isNotEmpty) {
            matchingRequest = exactRequest.first;
          } else {
            // Compatibilidad con reservas antiguas que no usaban el identificador
            // por índice de nombramiento. Solo se acepta una coincidencia inequívoca.
            final compatibleCandidates = candidates.where((request) {
              final requestVersion =
                  (request['declarationVersion'] as num?)?.toInt();
              return requestVersion == null || requestVersion == declaration.version;
            }).toList();

            if (compatibleCandidates.length == 1) {
              matchingRequest = compatibleCandidates.first;
            } else if (compatibleCandidates.length > 1) {
              // En registros migrados, compara los bloques para identificar el
              // nombramiento correcto cuando comparte aula con otro curso.
              final expectedSlots = appointment.blocks
                  .map((block) =>
                      '${block.day}|${block.startTime}|${block.endTime}')
                  .toSet();
              final matchingByHours = compatibleCandidates.where((request) {
                final requestSlots = ((request['weeklyHours'] as List?) ?? const [])
                    .whereType<Map>()
                    .map((slot) =>
                        '${slot['day']}|${slot['startTime']}|${slot['endTime']}')
                    .toSet();
                return requestSlots.length == expectedSlots.length &&
                    requestSlots.containsAll(expectedSlots);
              }).toList();
              if (matchingByHours.length == 1) {
                matchingRequest = matchingByHours.first;
              }
            }
          }

          // Si existen reservas de esta declaración, pero ninguna puede
          // identificarse con seguridad, no inventa una coincidencia.
          if (candidates.isNotEmpty && matchingRequest == null) continue;
        }

        final requestStatus = (matchingRequest?['status'] ?? '').toString().toUpperCase();
        final activeBlocks = matchingRequest == null
            ? appointment.blocks.map((block) => <String, String>{
                'day': block.day,
                'startTime': block.startTime,
                'endTime': block.endTime,
              }).toList()
            : ((matchingRequest['weeklyHours'] as List?) ?? const [])
                .whereType<Map>()
                .map((item) => Map<String, String>.from(
                    item.map((key, value) => MapEntry(key.toString(), value.toString()))))
                .toList();

        for (final block in activeBlocks) {
          final blockStart = _minutes(block['startTime'] ?? '');
          final blockEnd = _minutes(block['endTime'] ?? '');
          if (block['day'] != day || blockStart < 0 || blockEnd <= blockStart ||
              start >= blockEnd || end <= blockStart) {
            continue;
          }

          final isPending = requestStatus == 'PENDIENTE' ||
              requestStatus == 'PENDING' ||
              (requestStatus.isEmpty && declaration.state != 'FINALIZADA');
          final isReserved = requestStatus == 'APROBADA' ||
              requestStatus == 'APPROVED' ||
              (requestStatus.isEmpty && declaration.state == 'FINALIZADA');
          final location = appointment.workplace.trim().isEmpty
              ? 'Nombramiento'
              : appointment.workplace.trim();
          final label = '$location\n${block['startTime']}–${block['endTime']}';
          final requestDate = (matchingRequest?['updatedAt'] ??
                  matchingRequest?['createdAt'] ??
                  declaration.updatedAt)
              .toString();

          activeEntries.add({
            'key': '${appointment.classroomId}|${block['day']}|${block['startTime']}|${block['endTime']}',
            'label': label,
            'status': isPending ? 'PENDIENTE' : isReserved ? 'APROBADA' : 'DECLARADA',
            'sortDate': requestDate,
          });
        }

        if (matchingRequest == null) continue;
        final removed = ((matchingRequest['removedSlots'] as List?) ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item));
        for (final item in removed) {
          if (item['day'] != day) continue;
          final removedStart = _minutes((item['startTime'] ?? '').toString());
          final removedEnd = _minutes((item['endTime'] ?? '').toString());
          if (removedStart < 0 || removedEnd <= removedStart ||
              start >= removedEnd || end <= removedStart) {
            continue;
          }

          final removedAt = (item['removedAt'] ?? item['releasedAt'] ?? '').toString();
          releasedEntries.add({
            'key': '${matchingRequest['id'] ?? declaration.id}|$removedAt|$day|${item['startTime']}|${item['endTime']}',
            'day': day,
            'startTime': (item['startTime'] ?? '').toString(),
            'endTime': (item['endTime'] ?? '').toString(),
            'classroom': appointment.workplace,
            'reason': (item['releaseReason'] ?? item['reason'] ??
                    matchingRequest['lastRemovalReason'] ?? '')
                .toString(),
            'releasedByName': (item['releasedByName'] ?? item['removedByName'] ??
                    matchingRequest['lastRemovalByName'] ?? '')
                .toString(),
            'releasedAt': removedAt,
          });
        }
      }
    }

    // Las solicitudes especiales se guardan en su propia colección y no pertenecen
    // a una declaración. Se incorporan por separado al horario del profesor.
    for (final request in ownRequests.where((item) => item['_scheduleRecordType'] == 'SPECIAL')) {
      final status = (request['status'] ?? '').toString().toUpperCase();
      if (!['PENDING_APPROVAL', 'APPROVED'].contains(status)) continue;
      final storedDays = request['days'];
      final days = storedDays is List && storedDays.isNotEmpty
          ? storedDays.map((value) => value.toString()).toSet()
          : <String>{(request['day'] ?? '').toString()};
      if (!days.contains(day)) continue;
      final blockStart = _minutes((request['startTime'] ?? '').toString());
      final blockEnd = _minutes((request['endTime'] ?? '').toString());
      if (blockStart < 0 || blockEnd <= blockStart || start >= blockEnd || end <= blockStart) continue;
      final activity = (request['activity'] ?? 'Actividad especial').toString();
      final classroom = (request['classroomName'] ?? 'Aula').toString();
      activeEntries.add({
        'key': 'SPECIAL|${request['id'] ?? ''}|$day|${request['startTime']}|${request['endTime']}',
        'label': '$activity · $classroom\n${request['startTime']}–${request['endTime']}',
        'status': status == 'PENDING_APPROVAL' ? 'PENDIENTE' : 'APROBADA',
        'sortDate': (request['updatedAt'] ?? request['createdAt'] ?? '').toString(),
      });
    }

    // La solicitud activa siempre prevalece sobre el historial de una liberación anterior.
    // Así, si el profesor vuelve a solicitar la misma hora, solo se muestra la nueva solicitud.
    if (activeEntries.isNotEmpty) {
      activeEntries.sort((a, b) =>
          (b['sortDate'] ?? '').toString().compareTo((a['sortDate'] ?? '').toString()));
      final uniqueActive = <String, Map<String, dynamic>>{};
      for (final entry in activeEntries) {
        uniqueActive.putIfAbsent(entry['key'].toString(), () => entry);
      }
      final visibleEntries = uniqueActive.values.toList();
      final statuses = visibleEntries.map((item) => item['status'].toString()).toSet();
      final isPending = statuses.contains('PENDIENTE');
      final isReserved = statuses.contains('APROBADA');
      final backgroundColor = isPending
          ? AppPalette.schedulePending
          : isReserved
              ? AppPalette.scheduleReserved
              : AppPalette.scheduleDeclared;
      final foregroundColor = isPending
          ? AppPalette.schedulePendingText
          : isReserved
              ? AppPalette.scheduleReservedText
              : AppPalette.scheduleDeclaredText;
      final statusLabel = isPending
          ? 'Pendiente'
          : isReserved
              ? 'Reservado'
              : 'Horario declarado';
      final labels = visibleEntries
          .map((item) => item['label'].toString())
          .take(2)
          .toList();
      if (visibleEntries.length > 2) {
        labels.add('+${visibleEntries.length - 2} más');
      }

      return Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        alignment: Alignment.center,
        color: backgroundColor,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              statusLabel,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              labels.join('\n'),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: foregroundColor, fontSize: 7.8, height: 1.05),
            ),
          ],
        ),
      );
    }

    if (releasedEntries.isNotEmpty) {
      final uniqueReleased = <String, Map<String, dynamic>>{};
      for (final entry in releasedEntries) {
        uniqueReleased.putIfAbsent(entry['key'].toString(), () => entry);
      }
      final releases = uniqueReleased.values.toList()
        ..sort((a, b) => (b['releasedAt'] ?? '').toString().compareTo(
            (a['releasedAt'] ?? '').toString()));
      final first = releases.first;
      final releaseLabel = '${first['classroom']}\n${first['startTime']}–${first['endTime']}';
      final subtitle = releases.length > 1
          ? '$releaseLabel\n+${releases.length - 1} liberación(es)'
          : releaseLabel;

      return Material(
        color: AppPalette.scheduleReleased,
        child: InkWell(
          onTap: () => _showReleasedDetails(releases),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Liberado',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppPalette.scheduleReleasedText,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppPalette.scheduleReleasedText,
                    fontSize: 7.8,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      height: 48,
      alignment: Alignment.center,
      color: AppPalette.scheduleFree,
      child: const Text(
        'Libre',
        style: TextStyle(color: AppPalette.scheduleFreeText, fontSize: 10.5),
      ),
    );
  }

  /// Muestra los datos de la liberación seleccionada por el profesor.
  /// Explica el motivo, el responsable y la fecha del cambio de horario.
  /// Permite consultar el historial sin modificar la declaración original.
  Future<void> _showReleasedDetails(List<Map<String, dynamic>> releases) async {
    if (!mounted || releases.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.event_busy_outlined, color: AppPalette.scheduleReleasedText),
            SizedBox(width: 10),
            Expanded(child: Text('Horario liberado')),
          ],
        ),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: releases.map((release) {
                final reason = (release['reason'] ?? '').toString().trim();
                final releasedBy = (release['releasedByName'] ?? '').toString().trim();
                final releasedAt = (release['releasedAt'] ?? '').toString().trim();
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.scheduleReleased,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppPalette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (release['classroom'] ?? 'Aula').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${release['day']} · ${release['startTime']}–${release['endTime']}',
                        style: const TextStyle(color: AppPalette.ink, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      const Text('Motivo de liberación', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11)),
                      Text(
                        reason.isEmpty ? 'No se registró un motivo.' : reason,
                        style: const TextStyle(color: AppPalette.muted, fontSize: 12),
                      ),
                      if (releasedBy.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('Liberado por: $releasedBy', style: const TextStyle(color: AppPalette.muted, fontSize: 11)),
                      ],
                      if (releasedAt.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text('Fecha: $releasedAt', style: const TextStyle(color: AppPalette.muted, fontSize: 11)),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  /// Gestiona la operación header.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _header(String text) => Container(
        height: 40,
        alignment: Alignment.center,
        color: AppPalette.secondary,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
      );

  /// Gestiona la operación time Cell.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
  Widget _timeCell(int hour) => Container(
        height: 48,
        alignment: Alignment.center,
        color: AppPalette.background,
        child: Text('${_two(hour)}:00–${_two(hour + 1)}:00', style: const TextStyle(color: AppPalette.ink, fontSize: 10)),
      );

  /// Convierte una hora al número de minutos desde medianoche.
  /// Separa las partes de hora para realizar comparaciones de intervalos.
  /// Devuelve el valor numérico utilizado por la agenda.
  int _minutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return -1;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return -1;
    return hour * 60 + minute;
  }

  /// Asegura que un número se muestre con dos dígitos.
  /// Añade un cero inicial cuando el valor es menor que diez.
  /// Devuelve el texto utilizado para representar la hora.
  String _two(int value) => value.toString().padLeft(2, '0');
}

/// Muestra la leyenda de colores del horario personal.
/// Explica la diferencia entre bloques declarados, espacios libres y descanso.
/// Ayuda a interpretar la tabla semanal.
class _ScheduleLegend extends StatelessWidget {
  /// Crea una instancia de _ScheduleLegend.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _ScheduleLegend({required this.color, required this.label});
  final Color color;
  final String label;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: AppPalette.border),
            ),
          ),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: AppPalette.muted, fontSize: 11)),
        ],
      );
}
