import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/validation_service.dart';
import '../services/declaration_repository.dart';
import '../widgets/app_message.dart';

/// Formulario para crear una declaración o preparar su nueva versión.
class DeclarationFormPage extends StatefulWidget {
  const DeclarationFormPage({super.key, this.initialDeclaration, this.initialUser, this.repository});

  final Declaration? initialDeclaration;
  final AppUser? initialUser;
  final DeclarationRepository? repository;

  @override
  State<DeclarationFormPage> createState() => _DeclarationFormPageState();
}

class _DeclarationFormPageState extends State<DeclarationFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _idController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _unitController;
  late final TextEditingController _observationsController;
  late final List<_AppointmentDraft> _appointments;
  late final Future<List<String>>? _unitsFuture;
  late final Future<List<Map<String, dynamic>>>? _classroomsFuture;

  @override
  void initState() {
    super.initState();
    _unitsFuture = widget.repository?.listUnits();
    _classroomsFuture = widget.repository?.listClassrooms(campusId: widget.initialUser?.campusId, activeOnly: true);
    final initial = widget.initialDeclaration;
    _nameController = TextEditingController(text: initial?.ownerName ?? widget.initialUser?.name ?? '');
    _idController = TextEditingController(text: initial?.identification ?? widget.initialUser?.identification ?? '');
    _phoneController = TextEditingController(text: initial?.phone ?? widget.initialUser?.phone ?? '');
    _emailController = TextEditingController(text: initial?.email ?? widget.initialUser?.email ?? '');
    final savedUnit = initial?.unit ?? widget.initialUser?.unit ?? '';
    _unitController = TextEditingController(
      text: _isCampusName(savedUnit) ? '' : savedUnit,
    );
    _observationsController =
        TextEditingController(text: initial?.observations ?? '');
    _appointments = initial == null || initial.appointments.isEmpty
        ? [_AppointmentDraft()]
        : initial.appointments.map(_AppointmentDraft.fromModel).toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _idController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _unitController.dispose();
    _observationsController.dispose();
    for (final appointment in _appointments) {
      appointment.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVersion = widget.initialDeclaration?.state == 'DEVUELTA';
    final isEditingDraft = widget.initialDeclaration?.state == 'BORRADOR';
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text(isVersion ? 'Crear nueva versión' : isEditingDraft ? 'Editar borrador' : 'Nueva declaración'),
        backgroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                _intro(isVersion, isEditingDraft),
                const SizedBox(height: 18),
                _section(
                  title: '1. Datos del profesor',
                  subtitle: 'Revise que la información de contacto esté correcta.',
                  child: Column(
                    children: [
                      _field(_nameController, 'Nombre completo', required: true),
                      const SizedBox(height: 12),
                      _field(_idController, 'Identificación', required: true),
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, constraints) {
                        final wide = constraints.maxWidth > 580;
                        final phone = _field(_phoneController, 'Teléfono', required: true);
                        final email = _field(
                          _emailController,
                          'Correo electrónico',
                          required: true,
                          keyboardType: TextInputType.emailAddress,
                        );
                        if (!wide) {
                          return Column(children: [phone, const SizedBox(height: 12), email]);
                        }
                        return Row(children: [
                          Expanded(child: phone),
                          const SizedBox(width: 12),
                          Expanded(child: email),
                        ]);
                      }),
                      if ((widget.initialUser?.campusName ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 12),
                        InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Sede asignada (no editable)',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.location_on_outlined),
                            filled: true,
                            fillColor: Color(0xFFF2F6F8),
                          ),
                          child: Text(widget.initialUser!.campusName),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _unitField(),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ..._appointments.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _appointmentCard(entry.key, entry.value),
                    )),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _appointments.add(_AppointmentDraft())),
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar otro nombramiento o institución'),
                  ),
                ),
                const SizedBox(height: 16),
                _section(
                  title: '3. Observaciones',
                  subtitle: 'Docencia, horas de atención, preparación de lecciones u otra información complementaria.',
                  child: TextFormField(
                    controller: _observationsController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Escriba aquí las observaciones...',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const _RuleNotice(),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _saveDraft,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(isVersion ? 'Guardar nueva versión' : isEditingDraft ? 'Guardar cambios' : 'Guardar borrador'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _unitField() {
    final dataRepository = widget.repository;
    if (dataRepository == null) {
      return _field(_unitController, 'Unidad académica o administrativa', required: true);
    }
    return FutureBuilder<List<String>>(
      future: _unitsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return _field(_unitController, 'Unidad académica o administrativa', required: true);
        }
        final units = _uniqueUnitOptions([
          ...(snapshot.data ?? const <String>[]),
          if (_unitController.text.trim().isNotEmpty) _unitController.text.trim(),
        ]);
        // Las sedes se toman del perfil; no deben aparecer como unidades.
        if (units.isEmpty) {
          return _field(_unitController, 'Unidad académica o administrativa', required: true);
        }
        final selected = units.contains(_unitController.text) ? _unitController.text : null;
        return DropdownButtonFormField<String>(
          value: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Unidad académica o administrativa', border: OutlineInputBorder(), prefixIcon: Icon(Icons.account_balance_outlined)),
          hint: const Text('Seleccione una unidad'),
          items: units.map((unit) => DropdownMenuItem(value: unit, child: Text(unit))).toList(),
          validator: (value) {
            if (value == null || value.trim().isEmpty) return 'Seleccione una unidad.';
            if (_isCampusName(value)) return 'La sede ya está asignada a su perfil; indique la unidad correspondiente.';
            return null;
          },
          onChanged: (value) { if (value != null) setState(() => _unitController.text = value); },
        );
      },
    );
  }

  /// Devuelve opciones sin sedes ni duplicados por tildes o mayúsculas.
  List<String> _uniqueUnitOptions(Iterable<String> values) {
    final unique = <String, String>{};
    for (final raw in values) {
      final value = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (value.isEmpty || _isCampusName(value)) continue;
      unique.putIfAbsent(_unitKey(value), () => value);
    }
    final result = unique.values.toList()..sort();
    return result;
  }

  /// Normaliza nombres de unidad para detectar entradas equivalentes.
  String _unitKey(String value) => value.trim().toLowerCase()
      .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
      .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ü', 'u')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Identifica nombres de sedes para evitar mezclarlos con unidades académicas.
  bool _isCampusName(String value) {
    final normalized = value.trim().toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalized == 'sede del sur' || normalized == 'sede del pacifico';
  }

  Widget _intro(bool isVersion, bool isEditingDraft) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF123B53), Color(0xFF166B69)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          const Icon(Icons.assignment_outlined, size: 38, color: Colors.white),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                isVersion
                    ? 'Corrección de la versión ${widget.initialDeclaration!.version}'
                    : isEditingDraft
                        ? 'Editar borrador de la declaración'
                        : 'Declaración jurada de horario',
                style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Complete los datos y todos los bloques horarios. La validación se ejecuta antes de firmar.',
                style: TextStyle(color: Colors.white70, height: 1.35),
              ),
            ]),
          ),
        ]),
      );

  Widget _section({required String title, required String subtitle, required Widget child}) =>
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE0E7ED)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF18394B))),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: Color(0xFF667784), fontSize: 12.5)),
          const SizedBox(height: 16),
          child,
        ]),
      );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    TextInputType keyboardType = TextInputType.text,
  }) => TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return 'Este campo es obligatorio.';
          }
          if (label == 'Correo electrónico' && value != null && value.isNotEmpty && !value.contains('@')) {
            return 'Digite un correo válido.';
          }
          if (label == 'Unidad académica o administrativa' && value != null && _isCampusName(value)) {
            return 'La sede se asigna a su perfil; indique la unidad académica o administrativa.';
          }
          return null;
        },
      );

  /// Permite seleccionar un aula del catálogo para no escribir nombres manualmente.
  /// Los nombramientos externos siguen permitiendo escribir la institución.
  Widget _workplaceField(_AppointmentDraft draft) {
    if (draft.isExternal || widget.repository == null) {
      return _field(
        draft.workplace,
        draft.isExternal ? 'Nombre de la institución externa' : 'Aula o lugar de trabajo',
        required: true,
      );
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _classroomsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return const InputDecorator(
            decoration: InputDecoration(labelText: 'Aula', border: OutlineInputBorder()),
            child: Text('No se pudieron cargar las aulas.'),
          );
        }
        final rooms = snapshot.data ?? const <Map<String, dynamic>>[];
        final currentName = draft.workplace.text.trim();
        final byId = rooms.where((room) => (room['id'] ?? '').toString() == draft.classroomId).toList();
        final byName = rooms.where((room) => (room['name'] ?? '').toString() == currentName).toList();
        final matchedRoom = byId.isNotEmpty ? byId.first : (byName.isNotEmpty ? byName.first : null);
        final selectedValue = matchedRoom != null
            ? (matchedRoom['id'] ?? '').toString()
            : (currentName.isNotEmpty ? '__legacy_classroom__' : null);
        if (matchedRoom != null) {
          // Asocia los borradores anteriores al aula correspondiente del catálogo.
          draft.classroomId = (matchedRoom['id'] ?? '').toString();
          draft.workplace.text = (matchedRoom['name'] ?? currentName).toString();
        } else {
          // No conserva la referencia a un aula inactiva que ya no está en el catálogo.
          draft.classroomId = '';
        }
        final options = rooms.where((room) => (room['id'] ?? '').toString().isNotEmpty).toList();
        return DropdownButtonFormField<String>(
          value: selectedValue,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Aula o lugar de trabajo',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.meeting_room_outlined),
          ),
          hint: Text(options.isEmpty ? 'No hay aulas registradas' : 'Seleccione un aula'),
          items: [
            ...options.map((room) => DropdownMenuItem<String>(
              value: (room['id'] ?? '').toString(),
              child: Text((room['name'] ?? '').toString()),
            )),
            if (matchedRoom == null && currentName.isNotEmpty)
              DropdownMenuItem<String>(value: '__legacy_classroom__', child: Text(currentName)),
          ],
          validator: (value) => value == null || value.trim().isEmpty ? 'Seleccione un aula del catálogo.' : null,
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              if (value == '__legacy_classroom__') {
                draft.classroomId = '';
              } else {
                final selectedRooms = rooms.where((room) => (room['id'] ?? '').toString() == value).toList();
                if (selectedRooms.isNotEmpty) {
                  draft.classroomId = value;
                  draft.workplace.text = (selectedRooms.first['name'] ?? '').toString();
                }
              }
            });
          },
        );
      },
    );
  }

  Widget _appointmentCard(int index, _AppointmentDraft draft) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE0E7ED)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Color(0xFFE5F3F1), shape: BoxShape.circle),
              child: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF176B68))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '2.${index + 1} ${draft.isExternal ? 'Otra institución' : 'Nombramiento'}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF18394B)),
              ),
            ),
            if (_appointments.length > 1)
              IconButton(
                tooltip: 'Eliminar nombramiento',
                onPressed: () => setState(() {
                  _appointments.removeAt(index).dispose();
                }),
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              ),
          ]),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: draft.isExternal,
            onChanged: (value) => setState(() {
              draft.isExternal = value ?? false;
              draft.classroomId = '';
              draft.workplace.clear();
            }),
            title: const Text('Este horario corresponde a otra institución'),
            subtitle: const Text('Se tomará en cuenta para detectar conflictos entre trabajos.'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth > 600;
            final workplace = _workplaceField(draft);
            final position = _field(draft.position, 'Cargo o categoría', required: true);
            if (!wide) return Column(children: [workplace, const SizedBox(height: 12), position]);
            return Row(children: [Expanded(child: workplace), const SizedBox(width: 12), Expanded(child: position)]);
          }),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth > 600;
            final hours = _field(draft.expectedHours, 'Jornada esperada (horas/semana)', required: true, keyboardType: const TextInputType.numberWithOptions(decimal: true));
            final from = _dateField(draft.validFrom, 'Fecha de inicio');
            final to = _dateField(draft.validTo, 'Fecha de finalización');
            if (!wide) {
              return Column(children: [hours, const SizedBox(height: 12), from, const SizedBox(height: 12), to]);
            }
            return Row(children: [
              Expanded(flex: 2, child: hours),
              const SizedBox(width: 10),
              Expanded(child: from),
              const SizedBox(width: 10),
              Expanded(child: to),
            ]);
          }),
          const SizedBox(height: 18),
          const Divider(),
          Row(children: [
            const Icon(Icons.schedule, size: 20, color: Color(0xFF176B68)),
            const SizedBox(width: 8),
            const Expanded(child: Text('Bloques horarios', style: TextStyle(fontWeight: FontWeight.w700))),
            TextButton.icon(
              onPressed: () => setState(() => draft.blocks.add(_BlockDraft())),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Agregar bloque'),
            ),
          ]),
          const SizedBox(height: 8),
          ...draft.blocks.asMap().entries.map((blockEntry) => _blockRow(index, draft, blockEntry.key, blockEntry.value)),
        ]),
      );

  Widget _dateField(TextEditingController controller, String label) => TextFormField(
        controller: controller,
        readOnly: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), suffixIcon: const Icon(Icons.calendar_month)),
        onTap: () async {
          final initial = DateTime.tryParse(controller.text) ?? DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            helpText: label,
          );
          if (picked != null) {
            controller.text = _dateString(picked);
          }
        },
        validator: (value) => value == null || value.isEmpty ? 'Seleccione la fecha.' : null,
      );

  Widget _blockRow(int appointmentIndex, _AppointmentDraft appointment, int blockIndex, _BlockDraft block) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F9FB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE3E9EE)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  value: block.day,
                  decoration: const InputDecoration(labelText: 'Día', isDense: true, border: OutlineInputBorder()),
                  items: ValidationService.days.map((day) => DropdownMenuItem(value: day, child: Text(day))).toList(),
                  onChanged: (value) => setState(() => block.day = value ?? block.day),
                ),
              ),
              _timePicker(appointmentIndex, blockIndex, block.start, 'Hora inicial'),
              _timePicker(appointmentIndex, blockIndex, block.end, 'Hora final'),
              SizedBox(
                width: 195,
                child: TextFormField(
                  initialValue: block.institution,
                  decoration: const InputDecoration(labelText: 'Institución (opcional)', isDense: true, border: OutlineInputBorder()),
                  onChanged: (value) => block.institution = value,
                ),
              ),
              if (appointment.blocks.length > 1)
                IconButton(
                  tooltip: 'Quitar bloque',
                  onPressed: () => setState(() => appointment.blocks.removeAt(blockIndex)),
                  icon: const Icon(Icons.close, color: Colors.redAccent),
                ),
            ],
          ),
        ),
      );

  Widget _timePicker(int appointmentIndex, int blockIndex, TimeOfDay time, String label) => SizedBox(
        width: 125,
        child: OutlinedButton.icon(
          onPressed: () async {
            final picked = await showTimePicker(context: context, initialTime: time, helpText: label);
            if (picked != null) {
              setState(() {
                final block = _appointments[appointmentIndex].blocks[blockIndex];
                if (label == 'Hora inicial') {
                  block.start = picked;
                } else {
                  block.end = picked;
                }
              });
            }
          },
          icon: const Icon(Icons.access_time, size: 16),
          label: Text('${_formatTime(time)}', style: const TextStyle(fontSize: 13)),
        ),
      );

  /// Valida los campos y devuelve el borrador para que el controlador lo guarde.
  void _saveDraft() {
    if (!_formKey.currentState!.validate()) return;
    final appointments = <Appointment>[];
    for (final draft in _appointments) {
      final expectedHours = double.tryParse(draft.expectedHours.text.replaceAll(',', '.'));
      if (expectedHours == null || expectedHours < 0) {
        _showMessage('La jornada esperada debe ser un número válido.', isError: true);
        return;
      }
      if (draft.blocks.isEmpty) {
        _showMessage('Cada nombramiento debe tener al menos un bloque horario.', isError: true);
        return;
      }
      appointments.add(Appointment(
        workplace: draft.workplace.text.trim(),
        position: draft.position.text.trim(),
        expectedWeeklyHours: expectedHours,
        validFrom: draft.validFrom.text,
        validTo: draft.validTo.text,
        isExternal: draft.isExternal,
        classroomId: draft.isExternal ? '' : draft.classroomId,
        blocks: draft.blocks.map((block) => ScheduleBlock(
          day: block.day,
          startTime: _formatTime(block.start),
          endTime: _formatTime(block.end),
          institution: block.institution.trim(),
        )).toList(),
      ));
    }
    Navigator.of(context).pop(Declaration(
      id: widget.initialDeclaration?.id ?? 'draft',
      ownerUid: widget.initialDeclaration?.ownerUid ?? '',
      ownerName: _nameController.text.trim(),
      identification: _idController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
      unit: _unitController.text.trim(),
      period: widget.initialDeclaration?.period ?? '',
      state: 'BORRADOR',
      version: widget.initialDeclaration?.version ?? 1,
      createdAt: widget.initialDeclaration?.createdAt ?? '',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Profesor',
      supervisorUid: widget.initialDeclaration?.supervisorUid ?? '',
      appointments: appointments,
      observations: _observationsController.text.trim(),
      returnObservation: widget.initialDeclaration?.returnObservation ?? '',
      signatures: const [],
      events: const [],
      versionHistory: widget.initialDeclaration?.versionHistory ?? const [],
    ));
  }

  void _showMessage(String value, {bool isError = false}) {
    AppMessage.show(context, value, isError: isError);
  }

  String _dateString(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

class _AppointmentDraft {
  _AppointmentDraft({
    String workplace = '',
    String position = '',
    String expectedHours = '3',
    String? validFrom,
    String? validTo,
    bool isExternal = false,
    String classroomId = '',
    List<_BlockDraft>? blocks,
  })  : workplace = TextEditingController(text: workplace),
        position = TextEditingController(text: position),
        expectedHours = TextEditingController(text: expectedHours),
        validFrom = TextEditingController(text: validFrom ?? _today()),
        validTo = TextEditingController(text: validTo ?? _nextYear()),
        isExternal = isExternal,
        classroomId = classroomId,
        blocks = blocks ?? [_BlockDraft()];

  final TextEditingController workplace;
  final TextEditingController position;
  final TextEditingController expectedHours;
  final TextEditingController validFrom;
  final TextEditingController validTo;
  bool isExternal;
  String classroomId;
  final List<_BlockDraft> blocks;

  /// Crea los campos editables a partir de un nombramiento existente.
  factory _AppointmentDraft.fromModel(Appointment appointment) => _AppointmentDraft(
        workplace: appointment.workplace,
        position: appointment.position,
        expectedHours: appointment.expectedWeeklyHours.toString(),
        validFrom: appointment.validFrom,
        validTo: appointment.validTo,
        isExternal: appointment.isExternal,
        classroomId: appointment.classroomId,
        blocks: appointment.blocks.map(_BlockDraft.fromModel).toList(),
      );

  /// Libera los recursos de los campos de texto.
  void dispose() {
    workplace.dispose();
    position.dispose();
    expectedHours.dispose();
    validFrom.dispose();
    validTo.dispose();
  }

  static String _today() {
    final value = DateTime.now();
    return '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  }

  static String _nextYear() {
    final value = DateTime.now();
    final year = value.year + 1;
    return '$year-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  }
}

class _BlockDraft {
  _BlockDraft({this.day = 'Lunes', this.start = const TimeOfDay(hour: 8, minute: 0), this.end = const TimeOfDay(hour: 11, minute: 0), this.institution = ''});

  String day;
  TimeOfDay start;
  TimeOfDay end;
  String institution;

  /// Crea los campos de edición a partir de un bloque guardado.
  factory _BlockDraft.fromModel(ScheduleBlock block) => _BlockDraft(
        day: block.day,
        start: _parseTime(block.startTime),
        end: _parseTime(block.endTime),
        institution: block.institution,
      );

  static TimeOfDay _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 8, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }
}

class _RuleNotice extends StatelessWidget {
  const _RuleNotice();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E6),
          border: Border.all(color: const Color(0xFFF1D99D)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, color: Color(0xFF8C6500)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Reglas automáticas: no se permiten traslapes; ningún bloque puede invadir de 12:00 a 13:00; el máximo declarado por día es de 10 horas. La comparación con la jornada esperada aparece como advertencia.',
              style: TextStyle(color: Color(0xFF624A0A), height: 1.4),
            ),
          ),
        ]),
      );
}
