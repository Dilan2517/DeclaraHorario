import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../controllers/app_controller.dart';
import '../models/app_user.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Gestiona asignaciones académicas y solicitudes especiales de aula.
/// El superior distribuye cursos y el profesor responde a sus asignaciones.
/// Ambas operaciones consultan catálogos filtrados por la sede del perfil.
class TeachingAssignmentsPage extends StatefulWidget {
  const TeachingAssignmentsPage({super.key, required this.repository, required this.currentUser, required this.controller});
  final DeclarationRepository repository;
  final AppController controller;
  final AppUser currentUser;

  @override
  State<TeachingAssignmentsPage> createState() => _TeachingAssignmentsPageState();
}

class _TeachingAssignmentsPageState extends State<TeachingAssignmentsPage> {
  AppController get controller => widget.controller;
  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _assignments = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> _periods = [];
  String _teacherId = '', _courseId = '', _roomId = '', _periodId = '';
  final Set<String> _selectedDays = {'Lunes'};
  String _requestRoomId = '', _requestPeriodId = '';
  final Set<String> _requestSelectedDays = {'Lunes'};
  static const List<String> _weekDays = ['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado'];
  final _start = TextEditingController(text: '07:00');
  final _end = TextEditingController(text: '10:00');
  final _group = TextEditingController();
  final _notes = TextEditingController();
  static const List<String> _activities = ['Reunión', 'Tutoría', 'Examen especial', 'Actividad académica', 'Capacitación', 'Otra actividad institucional'];
  String _activity = 'Reunión';
  String _requestStart = '10:00';
  String _requestEnd = '11:00';
  final _requestNotes = TextEditingController();

  bool get _isSupervisor => widget.currentUser.role == UserRole.supervisor;
  bool get _isTeacher => widget.currentUser.role == UserRole.declarant;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _start.dispose(); _end.dispose(); _group.dispose(); _notes.dispose();
    _requestNotes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    var loadingSection = 'solicitudes especiales';
    try {
      final requests = await widget.repository.listSpecialClassroomRequests(widget.currentUser);
      loadingSection = 'aulas de la sede';
      final rooms = await widget.repository.listClassrooms(campusId: widget.currentUser.campusId);
      loadingSection = 'ciclos académicos';
      final periods = await widget.repository.listPeriods(acceptingOnly: true);
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _rooms = rooms;
        _periods = periods;
        _requestRoomId = _rooms.any((e) => e['id'] == _requestRoomId) ? _requestRoomId : (_rooms.isNotEmpty ? (_rooms.first['id'] ?? '').toString() : '');
        _requestPeriodId = _periods.any((e) => (e['id'] ?? e['periodId']) == _requestPeriodId) ? _requestPeriodId : (_periods.isNotEmpty ? (_periods.first['id'] ?? _periods.first['periodId'] ?? '').toString() : '');
      });
    } catch (error) {
      if (mounted) _message('No se pudieron cargar $loadingSection: ${_cleanError(error)}', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createAssignment() async {
    setState(() => _saving = true);
    try {
      if (_selectedDays.isEmpty) throw Exception('Seleccione al menos un día.');
      final selectedDays = _weekDays.where(_selectedDays.contains).toList();
      await widget.repository.createTeachingAssignment(
        actor: widget.currentUser,
        teacherUid: _teacherId,
        courseId: _courseId,
        classroomId: _roomId,
        periodId: _periodId,
        days: selectedDays,
        startTime: _start.text,
        endTime: _end.text,
        group: _group.text,
        notes: _notes.text,
      );
      _group.clear();
      _notes.clear();
      await _load();
      _message('Asignación enviada para ${selectedDays.length} día(s).');
    } catch (error) { _message(_cleanError(error), error: true); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _decideAssignment(Map<String, dynamic> item, bool accept) async {
    String reason = '';
    if (!accept) {
      final controller = TextEditingController();
      final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Rechazar asignación'),
        content: TextField(controller: controller, maxLines: 3, decoration: const InputDecoration(labelText: 'Motivo del rechazo')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Rechazar'))],
      ));
      controller.dispose(); if (value == null) return; reason = value;
    }
    try {
      await widget.repository.decideTeachingAssignment(teacher: widget.currentUser, assignmentId: (item['id'] ?? '').toString(), accept: accept, reason: reason);
      await _load(); _message(accept ? 'Asignación aceptada.' : 'Asignación rechazada.');
    } catch (error) { _message(_cleanError(error), error: true); }
  }

  Future<void> _createRequest() async {
    setState(() => _saving = true);
    try {
      if (_requestSelectedDays.isEmpty) throw Exception('Seleccione al menos un día.');
      final selectedDays = _weekDays.where(_requestSelectedDays.contains).toList();
      await widget.repository.createSpecialClassroomRequest(
        owner: widget.currentUser,
        classroomId: _requestRoomId,
        periodId: _requestPeriodId,
        days: selectedDays,
        startTime: _requestStart,
        endTime: _requestEnd,
        activity: _activity,
        notes: _requestNotes.text,
      );
      _activity = _activities.first;
      _requestStart = '10:00';
      _requestEnd = '11:00';
      _requestNotes.clear();
      await _load();
      _message('Solicitud enviada para ${selectedDays.length} día(s).');
    } catch (error) { _message(_cleanError(error), error: true); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _decideRequest(Map<String, dynamic> item, bool approve) async {
    String reason = '';
    if (!approve) {
      final controller = TextEditingController();
      final value = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Rechazar solicitud'),
        content: TextField(controller: controller, maxLines: 3, decoration: const InputDecoration(labelText: 'Motivo')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Rechazar'))],
      ));
      controller.dispose(); if (value == null) return; reason = value;
    }
    try {
      await widget.repository.decideSpecialClassroomRequest(actor: widget.currentUser, requestId: (item['id'] ?? '').toString(), approve: approve, reason: reason);
      await _load(); _message(approve ? 'Solicitud aprobada.' : 'Solicitud rechazada.');
    } catch (error) { _message(_cleanError(error), error: true); }
  }

  /// Convierte los errores técnicos en mensajes comprensibles para la interfaz.
  /// Identifica los rechazos de permisos de Firebase sin ocultar otros errores.
  /// Devuelve un mensaje útil para que se pueda diagnosticar el problema.
  String _cleanError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '').trim();
    if (message.contains('permission-denied')) {
      return 'Firebase rechazó el acceso. Verifique que su perfil esté activo, que su sede coincida y que las reglas permitan esta operación.';
    }
    if (message.contains('unavailable')) {
      return 'Firebase no está disponible en este momento. Compruebe su conexión e inténtelo nuevamente.';
    }
    return message.isEmpty ? 'Ocurrió un error inesperado.' : message;
  }

  void _message(String value, {bool error = false}) => AppMessage.show(context, value, isError: error);

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_isTeacher) _buildSpecialRequestForm(),
      _sectionTitle(_isSupervisor ? 'Solicitudes especiales por resolver' : 'Mis solicitudes especiales', _isSupervisor ? 'Revise y responda las solicitudes de aulas de su sede.' : 'Consulte las solicitudes de aulas para actividades que no corresponden a cursos regulares.'),
      if (_requests.isEmpty) _empty('No hay solicitudes especiales.') else ..._requests.map(_requestCard),
    ]);
  }

  List<Widget> _declarationActions() {
    final widgets = <Widget>[];
    final periodIds = _assignments.map((e) => (e['periodId'] ?? '').toString()).where((e) => e.isNotEmpty).toSet();
    for (final periodId in periodIds) {
      if (controller.declarations.any((d) => d.ownerUid == widget.currentUser.uid && d.periodId == periodId && d.state != 'ANULADA')) continue;
      final items = _assignments.where((e) => e['periodId'] == periodId && e['status'] != 'CANCELLED').toList();
      final accepted = items.where((e) => e['status'] == 'ACCEPTED').length;
      final pending = items.any((e) => e['status'] == 'PENDING_ACCEPTANCE');
      if (accepted == 0) continue;
      final periodName = (items.first['periodName'] ?? periodId).toString();
      widgets.add(Padding(padding: const EdgeInsets.only(top: 10), child: Card(color: const Color(0xFFEAF5EF), elevation: 0, child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Continuar con la declaración · $periodName', style: const TextStyle(fontWeight: FontWeight.w800)), Text('$accepted asignación(es) aceptada(s)${pending ? ' · Hay asignaciones pendientes' : ''}', style: const TextStyle(fontSize: 12, color: AppPalette.muted))])),
        FilledButton(onPressed: pending ? null : () async { try { await controller.createDeclarationFromAcceptedAssignments(periodId); await controller.refresh(); await _load(); _message('Declaración creada con las asignaciones aceptadas. Ya puede continuar con las firmas.'); } catch (error) { _message(_cleanError(error), error: true); } }, child: const Text('Generar declaración')),
      ])))));
    }
    return widgets;
  }

  Widget _buildAssignmentForm() => Card(elevation: 0, color: AppPalette.surfaceBlue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppPalette.border)), child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Nueva asignación académica', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
    const SizedBox(height: 5), const Text('Seleccione los registros existentes. La sede se obtiene del perfil del superior.', style: TextStyle(color: AppPalette.muted, fontSize: 12)),
    const SizedBox(height: 14),
    if (_teachers.isEmpty || _courses.isEmpty || _rooms.isEmpty || _periods.isEmpty) const Text('Para asignar, registre profesores activos, cursos, aulas y un ciclo académico activo en esta sede.'),
    _dropdown('Profesor', _teacherId, _teachers.map((e) => _option(e['uid'], '${e['name'] ?? e['email']} · ${e['email'] ?? ''}')).toList(), (v) => setState(() => _teacherId = v)),
    _dropdown('Curso', _courseId, _courses.map((e) => _option(e['id'], '${e['code'] ?? ''} · ${e['name'] ?? ''}')).toList(), (v) => setState(() => _courseId = v)),
    _dropdown('Aula', _roomId, _rooms.map((e) => _option(e['id'], '${e['name'] ?? ''} · ${e['building'] ?? ''}')).toList(), (v) => setState(() => _roomId = v)),
    _dropdown('Ciclo académico', _periodId, _periods.map((e) => _option(e['id'] ?? e['periodId'], e['name'])).toList(), (v) => setState(() => _periodId = v)),
    _daySelector('Días de la semana', _selectedDays, (day, selected) => setState(() { selected ? _selectedDays.add(day) : _selectedDays.remove(day); })),
    Row(children: [Expanded(child: _field(_start, 'Hora inicial (HH:mm)')), const SizedBox(width: 10), Expanded(child: _field(_end, 'Hora final (HH:mm)'))]),
    _field(_group, 'Grupo (opcional)'), _field(_notes, 'Observaciones (opcional)'),
    Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _saving || _teachers.isEmpty || _courses.isEmpty || _rooms.isEmpty || _periods.isEmpty ? null : _createAssignment, icon: const Icon(Icons.send), label: const Text('Enviar al profesor'))),
  ])));

  Widget _buildSpecialRequestForm() => Card(elevation: 0, color: const Color(0xFFF1F8FC), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppPalette.border)), child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Solicitar aula para otra actividad', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
    const SizedBox(height: 8),
    _dropdown('Tipo de actividad', _activity, _activities.map((value) => _option(value, value)).toList(), (value) => setState(() => _activity = value)),
    _dropdown('Aula', _requestRoomId, _rooms.map((e) => _option(e['id'], e['name'])).toList(), (v) => setState(() => _requestRoomId = v)),
    _dropdown('Ciclo académico', _requestPeriodId, _periods.map((e) => _option(e['id'] ?? e['periodId'], e['name'])).toList(), (v) => setState(() => _requestPeriodId = v)),
    _daySelector('Días de la semana', _requestSelectedDays, (day, selected) => setState(() { selected ? _requestSelectedDays.add(day) : _requestSelectedDays.remove(day); })),
    Row(children: [
      Expanded(child: _dropdown('Hora inicial', _requestStart, _requestStartOptions.map((value) => _option(value, value)).toList(), (value) => setState(() { _requestStart = value; if (_requestMinutes(_requestEnd) <= _requestMinutes(value)) _requestEnd = _nextRequestEnd(value); }))),
      const SizedBox(width: 10),
      Expanded(child: _dropdown('Hora final', _requestEnd, _requestEndOptions.where((value) => _requestMinutes(value) > _requestMinutes(_requestStart)).map((value) => _option(value, value)).toList(), (value) => setState(() => _requestEnd = value))),
    ]),
    const Padding(padding: EdgeInsets.only(top: 5), child: Text('Horario institucional: 07:00–12:00 y 13:00–20:00. El descanso no se puede reservar.', style: TextStyle(fontSize: 11, color: AppPalette.muted))),
    _field(_requestNotes, 'Observaciones (opcional)'),
    Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _saving || _rooms.isEmpty || _periods.isEmpty ? null : _createRequest, icon: const Icon(Icons.meeting_room_outlined), label: const Text('Enviar solicitud'))),
  ])));

  Widget _assignmentCard(Map<String, dynamic> item) {
    final pending = item['status'] == 'PENDING_ACCEPTANCE';
    return Card(elevation: 0, margin: const EdgeInsets.only(top: 9), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text('${item['courseCode'] ?? ''} · ${item['courseName'] ?? 'Curso'}', style: const TextStyle(fontWeight: FontWeight.w800))), _status(item['status'])]),
      const SizedBox(height: 7), Text('${item['teacherName'] ?? ''}  ·  ${item['classroomName'] ?? ''}'),
      Text('${item['periodName'] ?? ''}  ·  ${item['day'] ?? ''}  ·  ${item['startTime'] ?? ''}–${item['endTime'] ?? ''}', style: const TextStyle(color: AppPalette.muted)),
      if ((item['group'] ?? '').toString().isNotEmpty) Text('Grupo: ${item['group']}'),
      if ((item['decisionReason'] ?? '').toString().isNotEmpty) Text('Motivo: ${item['decisionReason']}'),
      if (_isTeacher && pending) Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: [TextButton(onPressed: () => _decideAssignment(item, false), child: const Text('Rechazar')), FilledButton(onPressed: () => _decideAssignment(item, true), child: const Text('Aceptar'))])),
    ])));
  }

  Widget _requestCard(Map<String, dynamic> item) {
    final pending = item['status'] == 'PENDING_APPROVAL';
    return Card(elevation: 0, margin: const EdgeInsets.only(top: 9), child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text((item['activity'] ?? 'Actividad especial').toString(), style: const TextStyle(fontWeight: FontWeight.w800))), _status(item['status'])]),
      Text('${item['ownerName'] ?? ''}${(item['ownerIdentification'] ?? '').toString().isEmpty ? '' : ' · Cédula: ${item['ownerIdentification']}'} · ${item['classroomName'] ?? ''}'),
      Text('${item['periodName'] ?? ''} · ${_requestDaysLabel(item)} · ${item['startTime'] ?? ''}–${item['endTime'] ?? ''}', style: const TextStyle(color: AppPalette.muted)),
      if ((item['decisionReason'] ?? '').toString().isNotEmpty) Text('Observación: ${item['decisionReason']}'),
      if (_isSupervisor && pending) Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: [TextButton(onPressed: () => _decideRequest(item, false), child: const Text('Rechazar')), FilledButton(onPressed: () => _decideRequest(item, true), child: const Text('Aprobar'))])),
    ])));
  }

  Widget _daySelector(String label, Set<String> selectedDays, void Function(String, bool) onChanged) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 12, color: AppPalette.muted)),
      const SizedBox(height: 5),
      Wrap(spacing: 6, runSpacing: 4, children: _weekDays.map((day) => FilterChip(
        label: Text(day),
        selected: selectedDays.contains(day),
        onSelected: (selected) => onChanged(day, selected),
        visualDensity: VisualDensity.compact,
      )).toList()),
    ]),
  );

  List<String> get _requestTimeOptions {
    final values = <String>[];
    for (var minutes = 7 * 60; minutes <= 20 * 60; minutes += 30) {
      if (minutes > 12 * 60 && minutes < 13 * 60) continue;
      values.add('${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}');
    }
    return values;
  }

  List<String> get _requestStartOptions => _requestTimeOptions.where((value) => value != '12:00' && value != '20:00').toList();
  List<String> get _requestEndOptions => _requestTimeOptions.where((value) => value != '07:00' && value != '13:00').toList();

  int _requestMinutes(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return -1;
    return (int.tryParse(parts[0]) ?? -1) * 60 + (int.tryParse(parts[1]) ?? -1);
  }

  String _nextRequestEnd(String start) {
    final next = _requestTimeOptions.where((value) => _requestMinutes(value) > _requestMinutes(start)).toList();
    return next.isEmpty ? '20:00' : next.first;
  }

  String _requestDaysLabel(Map<String, dynamic> item) {
    final value = item['days'];
    final days = value is List && value.isNotEmpty
        ? value.map((day) => day.toString()).toList()
        : <String>[(item['day'] ?? '').toString()];
    return days.where((day) => day.isNotEmpty).join(', ');
  }

  Widget _sectionTitle(String title, String subtitle) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)), Text(subtitle, style: const TextStyle(color: AppPalette.muted, fontSize: 12))]));
  Widget _empty(String text) => Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text(text, style: const TextStyle(color: AppPalette.muted)));
  Widget _status(dynamic value) { final s = (value ?? '').toString(); final label = {'PENDING_ACCEPTANCE':'Pendiente de aceptación','ACCEPTED':'Aceptada','REJECTED':'Rechazada','PENDING_APPROVAL':'Pendiente de aprobación','APPROVED':'Aprobada'}[s] ?? s; return Chip(label: Text(label, style: const TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact); }
  Widget _field(TextEditingController c, String label) => Padding(padding: const EdgeInsets.only(top: 9), child: TextField(controller: c, decoration: InputDecoration(labelText: label, isDense: true)));
  Widget _dropdown(String label, String value, List<DropdownMenuItem<String>> items, ValueChanged<String>? changed) => Padding(padding: const EdgeInsets.only(top: 9), child: DropdownButtonFormField<String>(value: items.any((e) => e.value == value) ? value : null, isExpanded: true, decoration: InputDecoration(labelText: label, isDense: true), items: items, onChanged: changed == null ? null : (next) { if (next != null) changed(next); }));
  DropdownMenuItem<String> _option(dynamic value, dynamic label) => DropdownMenuItem(value: (value ?? '').toString(), child: Text((label ?? '').toString(), overflow: TextOverflow.ellipsis));
}
