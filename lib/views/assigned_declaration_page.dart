import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../controllers/app_controller.dart';
import '../models/app_user.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Permite al superior crear declaraciones con los cursos, aulas y horarios asignados.
/// La declaración se guarda directamente en el expediente del profesor.
/// No muestra historial: los expedientes enviados se consultan en Declaraciones.
class AssignedDeclarationPage extends StatefulWidget {
  const AssignedDeclarationPage({super.key, required this.repository, required this.currentUser, required this.controller});

  final DeclarationRepository repository;
  final AppUser currentUser;
  final AppController controller;

  @override
  State<AssignedDeclarationPage> createState() => _AssignedDeclarationPageState();
}

class _AssignedDeclarationPageState extends State<AssignedDeclarationPage> {
  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _classrooms = [];
  List<Map<String, dynamic>> _periods = [];
  String _teacherId = '';
  String _periodId = '';
  final List<_ScheduleDraft> _schedules = [_ScheduleDraft()];

  static const _days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final item in _schedules) {
      item.group.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.repository.listUserProfiles(campusId: widget.currentUser.campusId),
        widget.repository.listCourses(campusId: widget.currentUser.campusId),
        widget.repository.listClassrooms(campusId: widget.currentUser.campusId, activeOnly: true),
        widget.repository.listPeriods(acceptingOnly: true),
      ]);
      if (!mounted) return;
      final teachers = (results[0] as List<Map<String, dynamic>>).where((item) =>
        ['declarant', 'declarante'].contains((item['role'] ?? '').toString()) &&
        item['active'] == true &&
        item['campusId'] == widget.currentUser.campusId &&
        item['supervisorUid'] == widget.currentUser.uid
      ).where((item) => (item['unit'] ?? '').toString().trim() == widget.currentUser.unit.trim()).toList();
      final courses = results[1] as List<Map<String, dynamic>>;
      final classrooms = results[2] as List<Map<String, dynamic>>;
      final periods = results[3] as List<Map<String, dynamic>>;
      setState(() {
        _teachers = teachers;
        _courses = courses;
        _classrooms = classrooms;
        _periods = periods;
        if (!_teachers.any((item) => item['uid'] == _teacherId)) _teacherId = _teachers.isEmpty ? '' : (_teachers.first['uid'] ?? '').toString();
        if (!_periods.any((item) => (item['id'] ?? item['periodId']) == _periodId)) _periodId = _periods.isEmpty ? '' : (_periods.first['id'] ?? _periods.first['periodId'] ?? '').toString();
        for (final row in _schedules) {
          if (!_courses.any((item) => item['id'] == row.courseId)) row.courseId = _courses.isEmpty ? '' : (_courses.first['id'] ?? '').toString();
          if (!_classrooms.any((item) => item['id'] == row.classroomId)) row.classroomId = _classrooms.isEmpty ? '' : (_classrooms.first['id'] ?? '').toString();
        }
      });
    } catch (error) {
      if (mounted) _message(error.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_teacherId.isEmpty || _periodId.isEmpty || _courses.isEmpty || _classrooms.isEmpty) {
      _message('Seleccione un profesor, un ciclo y complete los cursos y aulas.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final teacher = _teachers.firstWhere((item) => item['uid'] == _teacherId);
      final schedules = _schedules.map((row) => <String, dynamic>{
        'courseId': row.courseId,
        'classroomId': row.classroomId,
        'days': row.days.toList(),
        'startTime': row.startTime,
        'endTime': row.endTime,
        'group': row.group.text.trim(),
      }).toList();
      await widget.controller.createAssignedDeclaration(
        teacherProfile: teacher,
        periodId: _periodId,
        schedules: schedules,
      );
      await widget.controller.refresh();
      if (!mounted) return;
      for (final row in _schedules) {
        row.group.clear();
        row.days.clear();
      }
      setState(() {});
      _message('Declaración enviada al profesor para su aceptación.');
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value, {bool error = false}) => AppMessage.show(context, value, isError: error);

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 760;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppPalette.border)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Datos de la declaración', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              const Text('La sede se obtiene automáticamente del perfil del superior.', style: TextStyle(color: AppPalette.muted, fontSize: 12)),
              const SizedBox(height: 14),
              _dropdown('Profesor', _teacherId, _teachers.map((item) => _option(item['uid'], '${item['name'] ?? 'Profesor'} · ${item['email'] ?? ''}')).toList(), (value) => setState(() => _teacherId = value)),
              _dropdown('Ciclo académico', _periodId, _periods.map((item) => _option(item['id'] ?? item['periodId'], item['name'])).toList(), (value) => setState(() => _periodId = value)),
              const SizedBox(height: 20),
              Row(children: [const Expanded(child: Text('Cursos y horarios', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))), TextButton.icon(onPressed: _addSchedule, icon: const Icon(Icons.add), label: const Text('Agregar curso'))]),
              const SizedBox(height: 8),
              ...List.generate(_schedules.length, (index) => _scheduleCard(index, compact)),
              const SizedBox(height: 14),
              Align(alignment: Alignment.centerRight, child: FilledButton.icon(
                onPressed: _saving || _teachers.isEmpty || _courses.isEmpty || _classrooms.isEmpty || _periods.isEmpty ? null : _submit,
                icon: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
                label: Text(_saving ? 'Enviando...' : 'Enviar declaración al profesor'),
              )),
              if (_teachers.isEmpty || _courses.isEmpty || _classrooms.isEmpty || _periods.isEmpty) ...[
                const SizedBox(height: 10),
                const Text('Para crear una declaración deben existir profesores activos asignados a su perfil, cursos de la sede, aulas activas y un ciclo abierto.', style: TextStyle(color: AppPalette.warning, fontSize: 12)),
              ],
            ]),
          ),
        ),
      ]);
    });
  }

  Widget _scheduleCard(int index, bool compact) {
    final row = _schedules[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF6FAFD), borderRadius: BorderRadius.circular(13), border: Border.all(color: AppPalette.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text('Curso ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800))), if (_schedules.length > 1) IconButton(tooltip: 'Quitar curso', onPressed: () => _removeSchedule(index), icon: const Icon(Icons.delete_outline, color: AppPalette.danger))]),
        if (compact) ...[
          _dropdown('Curso', row.courseId, _courses.map((item) => _option(item['id'], '${item['code'] ?? ''} · ${item['name'] ?? ''}')).toList(), (value) => setState(() => row.courseId = value)),
          _dropdown('Aula', row.classroomId, _classrooms.map((item) => _option(item['id'], item['name'])).toList(), (value) => setState(() => row.classroomId = value)),
        ] else Row(children: [
          Expanded(child: _dropdown('Curso', row.courseId, _courses.map((item) => _option(item['id'], '${item['code'] ?? ''} · ${item['name'] ?? ''}')).toList(), (value) => setState(() => row.courseId = value))),
          const SizedBox(width: 12),
          Expanded(child: _dropdown('Aula', row.classroomId, _classrooms.map((item) => _option(item['id'], item['name'])).toList(), (value) => setState(() => row.classroomId = value))),
        ]),
        const SizedBox(height: 12),
        const Text('Días de la semana', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppPalette.ink)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, runSpacing: 7, children: _days.map((day) {
          final selected = row.days.contains(day);
          return FilterChip(
            label: Text(day),
            selected: selected,
            showCheckmark: true,
            visualDensity: VisualDensity.compact,
            onSelected: (value) => setState(() => value ? row.days.add(day) : row.days.remove(day)),
          );
        }).toList()),
        const SizedBox(height: 12),
        if (compact) ...[
          _dropdown('Hora inicial', row.startTime, _startOptions.map((value) => _option(value, value)).toList(), (value) => setState(() { row.startTime = value; if (_minutes(row.endTime) <= _minutes(value)) row.endTime = _nextEnd(value); })),
          _dropdown('Hora final', row.endTime, _endOptions.where((value) => _minutes(value) > _minutes(row.startTime)).map((value) => _option(value, value)).toList(), (value) => setState(() => row.endTime = value)),
        ] else Row(children: [
          Expanded(child: _dropdown('Hora inicial', row.startTime, _startOptions.map((value) => _option(value, value)).toList(), (value) => setState(() { row.startTime = value; if (_minutes(row.endTime) <= _minutes(value)) row.endTime = _nextEnd(value); }))),
          const SizedBox(width: 12),
          Expanded(child: _dropdown('Hora final', row.endTime, _endOptions.where((value) => _minutes(value) > _minutes(row.startTime)).map((value) => _option(value, value)).toList(), (value) => setState(() => row.endTime = value))),
        ]),
        const SizedBox(height: 5),
        const Text('Horario institucional: 07:00–12:00 y 13:00–20:00. El descanso no se puede reservar.', style: TextStyle(fontSize: 11, color: AppPalette.muted)),
        const SizedBox(height: 8),
        TextField(controller: row.group, decoration: const InputDecoration(labelText: 'Grupo (opcional)', isDense: true)),
      ]),
    );
  }

  void _addSchedule() {
    setState(() => _schedules.add(_ScheduleDraft(
      courseId: _courses.isEmpty ? '' : (_courses.first['id'] ?? '').toString(),
      classroomId: _classrooms.isEmpty ? '' : (_classrooms.first['id'] ?? '').toString(),
    )));
  }

  void _removeSchedule(int index) {
    final removed = _schedules.removeAt(index);
    removed.group.dispose();
    setState(() {});
  }

  List<String> get _startOptions => _timeOptions.where((value) => value != '12:00' && value != '20:00').toList();
  List<String> get _endOptions => _timeOptions.where((value) => value != '07:00' && value != '13:00').toList();

  List<String> get _timeOptions {
    final values = <String>[];
    for (var minutes = 7 * 60; minutes <= 20 * 60; minutes += 30) {
      if (minutes > 12 * 60 && minutes < 13 * 60) continue;
      values.add('${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}');
    }
    return values;
  }

  int _minutes(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  String _nextEnd(String start) {
    final index = _timeOptions.indexOf(start);
    return _timeOptions[(index + 1).clamp(0, _timeOptions.length - 1).toInt()];
  }

  Widget _dropdown(String label, String value, List<DropdownMenuItem<String>> items, ValueChanged<String>? onChanged) {
    final validValue = items.any((item) => item.value == value) ? value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: DropdownButtonFormField<String>(
        value: validValue,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: items,
        onChanged: onChanged == null ? null : (next) { if (next != null) onChanged(next); },
      ),
    );
  }

  DropdownMenuItem<String> _option(dynamic value, dynamic label) => DropdownMenuItem<String>(
    value: (value ?? '').toString(),
    child: Text((label ?? '').toString(), overflow: TextOverflow.ellipsis),
  );
}

class _ScheduleDraft {
  _ScheduleDraft({this.courseId = '', this.classroomId = ''});
  String courseId;
  String classroomId;
  final Set<String> days = {};
  String startTime = '07:00';
  String endTime = '08:00';
  final TextEditingController group = TextEditingController();
}
