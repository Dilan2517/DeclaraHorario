import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Gestiona el catálogo de aulas y las solicitudes semanales de los profesores.
class ClassroomsPage extends StatefulWidget {
  const ClassroomsPage({
    super.key,
    required this.repository,
    required this.currentUser,
  });

  final DeclarationRepository repository;
  final AppUser currentUser;

  @override
  State<ClassroomsPage> createState() => _ClassroomsPageState();
}

class _ClassroomsPageState extends State<ClassroomsPage> {
  late Future<List<Map<String, dynamic>>> _classroomsFuture;
  late Future<List<Map<String, dynamic>>> _requestsFuture;
  List<Map<String, dynamic>> _requestCache = [];
  bool _busy = false;

  bool get _isAdmin => widget.currentUser.role == UserRole.admin;
  bool get _isProfessor => widget.currentUser.role == UserRole.declarant;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _classroomsFuture = widget.repository.listClassrooms(
      campusId: _isAdmin ? null : widget.currentUser.campusId,
      activeOnly: false,
    );
    _requestsFuture = widget.repository.listClassroomRequests(widget.currentUser);
    _requestsFuture.then((items) {
      if (mounted) setState(() => _requestCache = items);
    }, onError: (_) {});
  }

  Future<void> _refresh() async {
    setState(() {
      _reload();
    });
    await Future.wait([_classroomsFuture, _requestsFuture]);
  }

  void _message(String text, {bool error = false}) {
    if (mounted) AppMessage.show(context, text, isError: error);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _introPanel(),
        const SizedBox(height: 18),
        _sectionPanel(
          title: _isAdmin ? 'Catálogo de aulas' : 'Aulas de mi sede',
          icon: Icons.meeting_room_outlined,
          action: _isAdmin
              ? FilledButton.icon(
                  onPressed: _busy ? null : () => _editClassroom(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar aula'),
                )
              : IconButton(
                  tooltip: 'Actualizar',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _classroomsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ));
              }
              if (snapshot.hasError) return _errorText(snapshot.error.toString());
              final rooms = snapshot.data ?? const <Map<String, dynamic>>[];
              if (rooms.isEmpty) {
                return _emptyText(_isAdmin
                    ? 'Todavía no hay aulas registradas. Agregue la primera para comenzar.'
                    : 'Todavía no hay aulas registradas para su sede.');
              }
              return Column(
                children: rooms.map((room) => _roomCard(room)).toList(),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        _sectionPanel(
          title: _isAdmin ? 'Solicitudes de uso de aulas' : 'Mis solicitudes de aula',
          icon: Icons.event_available_outlined,
          action: _isProfessor
              ? FilledButton.icon(
                  onPressed: _busy ? null : _createRequest,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Solicitar horario'),
                )
              : IconButton(
                  tooltip: 'Actualizar solicitudes',
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                ),
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _requestsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(),
                ));
              }
              if (snapshot.hasError) return _errorText(snapshot.error.toString());
              final requests = snapshot.data ?? const <Map<String, dynamic>>[];
              if (requests.isEmpty) {
                return _emptyText(_isAdmin
                    ? 'No hay solicitudes de uso de aulas.'
                    : 'Todavía no ha solicitado horarios para ninguna aula.');
              }
              return Column(
                children: requests.map((request) => _requestCard(request)).toList(),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _introPanel() => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF123B53), Color(0xFF176B68)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.meeting_room_outlined, color: Colors.white, size: 32),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Aulas y horarios semanales', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                  SizedBox(height: 5),
                  Text('Administre las aulas, registre su disponibilidad semanal y tramite solicitudes de uso. Las solicitudes pendientes no reservan el horario; solo las aprobadas ocupan esos espacios.', style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 12.5)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _sectionPanel({required String title, required IconData icon, required Widget child, Widget? action}) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE1E7EB)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: const Color(0xFF176B68), size: 22),
            const SizedBox(width: 9),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1D4052)))),
            if (action != null) action,
          ]),
          const SizedBox(height: 12),
          child,
        ]),
      );

  Widget _roomCard(Map<String, dynamic> room) {
    final active = room['active'] == true;
    final slots = _slots(room['weeklyHours']);
    final weeklyHours = slots.fold<double>(0, (sum, slot) => sum + _slotHours(slot));
    final approvedHours = _requestCache.where((request) => request['classroomId'] == room['id'] && request['status'] == 'APROBADA')
        .fold<double>(0, (sum, request) => sum + _slots(request['weeklyHours']).fold<double>(0, (slotSum, slot) => slotSum + _slotHours(slot)));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4EAEE)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 42, height: 42, decoration: const BoxDecoration(color: Color(0xFFE3F2F0), shape: BoxShape.circle), child: const Icon(Icons.meeting_room_outlined, color: Color(0xFF176B68))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((room['name'] ?? 'Aula').toString(), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1D4052))),
          const SizedBox(height: 3),
          Text('${room['campusName'] ?? ''} · ${room['building'] ?? 'Ubicación no indicada'} · Capacidad: ${room['capacity'] ?? 0}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF75848E))),
          const SizedBox(height: 5),
          Text('${active ? 'Activa' : 'Inactiva'} · ${weeklyHours.toStringAsFixed(1)} horas disponibles por semana', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: active ? const Color(0xFF24805F) : const Color(0xFFAD5449))),
          const SizedBox(height: 3),
          Text('${_isAdmin ? 'Horas reservadas' : 'Tus horas aprobadas'}: ${approvedHours.toStringAsFixed(1)} h/semana', style: const TextStyle(fontSize: 11, color: Color(0xFF536C7A))),
          const SizedBox(height: 6),
          Text(slots.isEmpty ? 'Sin disponibilidad registrada.' : slots.map((slot) => '${slot['day']} ${slot['startTime']}-${slot['endTime']}').join('  ·  '), style: const TextStyle(fontSize: 11.5, color: Color(0xFF536C7A), height: 1.4)),
        ])),
        if (_isAdmin)
          IconButton(
            tooltip: 'Modificar aula',
            onPressed: _busy ? null : () => _editClassroom(room),
            icon: const Icon(Icons.edit_outlined, color: Color(0xFF176B68)),
          ),
      ]),
    );
  }

  Widget _requestCard(Map<String, dynamic> request) {
    final status = (request['status'] ?? 'PENDIENTE').toString();
    final blocks = _slots(request['weeklyHours']);
    final weeklyHours = blocks.fold<double>(0, (sum, slot) => sum + _slotHours(slot));
    final approved = status == 'APROBADA';
    final rejected = status == 'RECHAZADA';
    final statusColor = approved ? const Color(0xFF24805F) : rejected ? const Color(0xFFB35349) : const Color(0xFF92702C);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFB), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE4EAEE))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text((request['classroomName'] ?? 'Aula').toString(), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1D4052)))),
          Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: statusColor)),
        ]),
        const SizedBox(height: 4),
        Text('${request['ownerName'] ?? 'Profesor'} · ${request['campusName'] ?? ''} · ${weeklyHours.toStringAsFixed(1)} h/semana', style: const TextStyle(fontSize: 11.5, color: Color(0xFF75848E))),
        const SizedBox(height: 7),
        Text(blocks.map((slot) => '${slot['day']} ${slot['startTime']}-${slot['endTime']}').join('  ·  '), style: const TextStyle(fontSize: 11.5, color: Color(0xFF536C7A), height: 1.4)),
        if ((request['observation'] ?? '').toString().trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text('Observación del profesor: ${request['observation']}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF536C7A))),
        ],
        if ((request['decisionObservation'] ?? '').toString().trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text('Respuesta: ${request['decisionObservation']}', style: const TextStyle(fontSize: 11.5, color: Color(0xFF536C7A))),
        ],
        if (_isAdmin && status == 'PENDIENTE') ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _busy ? null : () => _decideRequest(request, true), icon: const Icon(Icons.check, size: 17), label: const Text('Aprobar')),
            OutlinedButton.icon(onPressed: _busy ? null : () => _decideRequest(request, false), icon: const Icon(Icons.close, size: 17), label: const Text('Rechazar')),
          ]),
        ],
        if (status == 'PENDIENTE') const Padding(
          padding: EdgeInsets.only(top: 7),
          child: Text('Pendiente de aprobación: este horario todavía no ocupa el aula.', style: TextStyle(fontSize: 11, color: Color(0xFF92702C))),
        ),
      ]),
    );
  }

  Future<void> _editClassroom([Map<String, dynamic>? room]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ClassroomEditor(initialRoom: room),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.saveClassroom(
        id: (room?['id'] ?? '').toString(),
        name: result['name'] as String,
        campusId: result['campusId'] as String,
        building: result['building'] as String,
        capacity: result['capacity'] as int,
        weeklyHours: _slots(result['weeklyHours']),
        active: result['active'] as bool,
      );
      _message(room == null ? 'Aula registrada.' : 'Aula actualizada.');
      await _refresh();
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createRequest() async {
    final rooms = await widget.repository.listClassrooms(campusId: widget.currentUser.campusId, activeOnly: true);
    if (!mounted) return;
    if (rooms.isEmpty) {
      _message('No hay aulas activas en su sede. Solicite al administrador que registre una.', error: true);
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ClassroomRequestEditor(classrooms: rooms),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.createClassroomRequest(
        user: widget.currentUser,
        classroomId: result['classroomId'] as String,
        weeklyHours: _slots(result['weeklyHours']),
        observation: (result['observation'] ?? '').toString(),
      );
      _message('Solicitud enviada. Las horas no se reservarán hasta que se aprueben.');
      await _refresh();
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decideRequest(Map<String, dynamic> request, bool approve) async {
    String observation = '';
    if (!approve) {
      observation = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const _RejectionReasonDialog(),
          ) ?? '';
      if (observation.trim().isEmpty) return;
    }
    setState(() => _busy = true);
    try {
      await widget.repository.decideClassroomRequest(
        requestId: (request['id'] ?? '').toString(),
        approve: approve,
        admin: widget.currentUser,
        observation: observation,
      );
      _message(approve ? 'Solicitud aprobada. El horario ya reserva el aula.' : 'Solicitud rechazada.');
      await _refresh();
    } catch (error) {
      _message(_cleanError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _errorText(String message) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text('No se pudo cargar la información: ${_cleanError(Exception(message))}', style: const TextStyle(color: Color(0xFFB35349))),
      );

  Widget _emptyText(String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        child: Text(value, style: const TextStyle(color: Color(0xFF75848E), fontSize: 12.5)),
      );

  String _cleanError(Object error) => error.toString().replaceFirst('Exception: ', '');

  List<Map<String, String>> _slots(dynamic value) => ((value as List?) ?? const [])
      .whereType<Map>()
      .map((slot) => Map<String, String>.from(slot.map((key, value) => MapEntry(key.toString(), value.toString()))))
      .toList();

  double _slotHours(Map<String, String> slot) {
    int minutes(String value) {
      final parts = value.split(':');
      if (parts.length != 2) return 0;
      return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
    }
    final total = minutes(slot['endTime'] ?? '') - minutes(slot['startTime'] ?? '');
    return total > 0 ? total / 60 : 0;
  }
}

class _ClassroomEditor extends StatefulWidget {
  const _ClassroomEditor({this.initialRoom});
  final Map<String, dynamic>? initialRoom;

  @override
  State<_ClassroomEditor> createState() => _ClassroomEditorState();
}

class _ClassroomEditorState extends State<_ClassroomEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _buildingController;
  late final TextEditingController _capacityController;
  late String _campusId;
  late bool _active;
  late List<Map<String, String>> _weeklyHours;

  @override
  void initState() {
    super.initState();
    final room = widget.initialRoom;
    _nameController = TextEditingController(text: (room?['name'] ?? '').toString());
    _buildingController = TextEditingController(text: (room?['building'] ?? '').toString());
    _capacityController = TextEditingController(text: (room?['capacity'] ?? 30).toString());
    _campusId = (room?['campusId'] ?? 'sur').toString();
    _active = room?['active'] != false;
    _weeklyHours = ((room?['weeklyHours'] as List?) ?? const []).whereType<Map>()
        .map((slot) => Map<String, String>.from(slot.map((key, value) => MapEntry(key.toString(), value.toString())))).toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _buildingController.dispose();
    _capacityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.initialRoom == null ? 'Registrar aula' : 'Modificar aula'),
        content: SizedBox(
          width: 620,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(controller: _nameController, decoration: const InputDecoration(labelText: 'Nombre o código del aula', border: OutlineInputBorder()), validator: (v) => (v ?? '').trim().isEmpty ? 'Digite el nombre del aula.' : null),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _campusId,
                  decoration: const InputDecoration(labelText: 'Sede', border: OutlineInputBorder()),
                  items: const [DropdownMenuItem(value: 'sur', child: Text('Sede del Sur')), DropdownMenuItem(value: 'pacifico', child: Text('Sede del Pacífico'))],
                  onChanged: (value) { if (value != null) setState(() => _campusId = value); },
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _buildingController, decoration: const InputDecoration(labelText: 'Edificio o ubicación', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextFormField(controller: _capacityController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Capacidad (personas)', border: OutlineInputBorder()), validator: (v) { final value = int.tryParse((v ?? '').trim()); return value == null || value < 1 || value > 500 ? 'Indique una capacidad entre 1 y 500.' : null; }),
                const SizedBox(height: 16),
                _WeeklyScheduleEditor(label: 'Disponibilidad semanal del aula', initialSlots: _weeklyHours, onChanged: (slots) => _weeklyHours = slots),
                const SizedBox(height: 8),
                SwitchListTile(contentPadding: EdgeInsets.zero, value: _active, onChanged: (value) => setState(() => _active = value), title: const Text('Aula activa'), subtitle: const Text('Las aulas inactivas no pueden recibir nuevas solicitudes.')),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_weeklyHours.isEmpty) {
              AppMessage.show(context, 'Agregue al menos un bloque de disponibilidad semanal.', isError: true);
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _nameController.text.trim(),
              'campusId': _campusId,
              'building': _buildingController.text.trim(),
              'capacity': int.parse(_capacityController.text.trim()),
              'weeklyHours': _weeklyHours,
              'active': _active,
            });
          }, child: const Text('Guardar aula')),
        ],
      );
}

class _ClassroomRequestEditor extends StatefulWidget {
  const _ClassroomRequestEditor({required this.classrooms});
  final List<Map<String, dynamic>> classrooms;

  @override
  State<_ClassroomRequestEditor> createState() => _ClassroomRequestEditorState();
}

class _ClassroomRequestEditorState extends State<_ClassroomRequestEditor> {
  final _formKey = GlobalKey<FormState>();
  final _observationController = TextEditingController();
  late String _classroomId;
  late List<Map<String, String>> _weeklyHours;

  @override
  void initState() {
    super.initState();
    _classroomId = (widget.classrooms.first['id'] ?? '').toString();
    _weeklyHours = <Map<String, String>>[];
  }

  @override
  void dispose() {
    _observationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Solicitar horario semanal'),
        content: SizedBox(
          width: 640,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                DropdownButtonFormField<String>(
                  value: _classroomId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Aula', border: OutlineInputBorder()),
                  items: widget.classrooms.map((room) => DropdownMenuItem(value: (room['id'] ?? '').toString(), child: Text('${room['name']} · ${room['building'] ?? room['campusName'] ?? ''}'))).toList(),
                  onChanged: (value) { if (value != null) setState(() => _classroomId = value); },
                ),
                const SizedBox(height: 16),
                _WeeklyScheduleEditor(label: 'Horas semanales solicitadas', initialSlots: _weeklyHours, onChanged: (slots) => _weeklyHours = slots),
                const SizedBox(height: 12),
                TextFormField(controller: _observationController, maxLines: 2, decoration: const InputDecoration(labelText: 'Observación (opcional)', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                const Text('Las horas permanecen pendientes y no bloquean el aula hasta que Administración las apruebe.', style: TextStyle(color: Color(0xFF92702C), fontSize: 12)),
              ]),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            if (_weeklyHours.isEmpty) {
              AppMessage.show(context, 'Agregue al menos un bloque semanal.', isError: true);
              return;
            }
            Navigator.pop(context, <String, dynamic>{'classroomId': _classroomId, 'weeklyHours': _weeklyHours, 'observation': _observationController.text.trim()});
          }, child: const Text('Enviar solicitud')),
        ],
      );
}

class _WeeklyScheduleEditor extends StatefulWidget {
  const _WeeklyScheduleEditor({required this.label, required this.initialSlots, required this.onChanged});
  final String label;
  final List<Map<String, String>> initialSlots;
  final ValueChanged<List<Map<String, String>>> onChanged;

  @override
  State<_WeeklyScheduleEditor> createState() => _WeeklyScheduleEditorState();
}

class _WeeklyScheduleEditorState extends State<_WeeklyScheduleEditor> {
  static const _days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
  late List<Map<String, String>> _slots;

  @override
  void initState() {
    super.initState();
    _slots = widget.initialSlots.map((slot) => Map<String, String>.from(slot)).toList();
    _publish();
  }

  void _publish() => widget.onChanged(_slots.map((slot) => Map<String, String>.from(slot)).toList());

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))), TextButton.icon(onPressed: () => setState(() { _slots.add({'day': 'Lunes', 'startTime': '08:00', 'endTime': '10:00'}); _publish(); }), icon: const Icon(Icons.add, size: 17), label: const Text('Agregar bloque'))]),
        if (_slots.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('No hay bloques registrados.', style: TextStyle(fontSize: 12, color: Color(0xFF75848E)))),
        ..._slots.asMap().entries.map((entry) => Container(
          margin: const EdgeInsets.only(top: 7),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: const Color(0xFFF6F9FA), borderRadius: BorderRadius.circular(9)),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 6, children: [
            SizedBox(width: 120, child: DropdownButtonFormField<String>(value: _days.contains(entry.value['day']) ? entry.value['day'] : 'Lunes', isDense: true, decoration: const InputDecoration(labelText: 'Día', border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8)), items: _days.map((day) => DropdownMenuItem(value: day, child: Text(day))).toList(), onChanged: (value) { if (value == null) return; setState(() { _slots[entry.key]['day'] = value; _publish(); }); })),
            OutlinedButton(onPressed: () => _pickTime(entry.key, 'startTime'), child: Text('Desde ${entry.value['startTime']}')),
            OutlinedButton(onPressed: () => _pickTime(entry.key, 'endTime'), child: Text('Hasta ${entry.value['endTime']}')),
            IconButton(tooltip: 'Eliminar bloque', onPressed: () => setState(() { _slots.removeAt(entry.key); _publish(); }), icon: const Icon(Icons.delete_outline, color: Colors.redAccent)),
          ]),
        )),
      ]);

  Future<void> _pickTime(int index, String key) async {
    final value = (_slots[index][key] ?? '08:00').split(':');
    final initial = TimeOfDay(hour: int.tryParse(value[0]) ?? 8, minute: value.length > 1 ? int.tryParse(value[1]) ?? 0 : 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    setState(() { _slots[index][key] = formatted; _publish(); });
  }
}


class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog();

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Rechazar solicitud'),
        content: TextField(
          controller: _controller,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Motivo del rechazo',
            errorText: _error,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (_controller.text.trim().isEmpty) {
              setState(() => _error = 'Escriba el motivo del rechazo.');
              return;
            }
            Navigator.pop(context, _controller.text.trim());
          }, child: const Text('Rechazar')),
        ],
      );
}
