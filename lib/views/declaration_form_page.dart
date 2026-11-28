import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/declaration_repository.dart';
import '../services/validation_service.dart';
import '../widgets/app_message.dart';

/// Presenta el formulario para crear o corregir una declaración.
/// Permite seleccionar período, registrar nombramientos y validar horarios.
/// Entrega al controlador los datos cuando el formulario es válido.
class DeclarationFormPage extends StatefulWidget {
  /// Crea una instancia de DeclarationFormPage.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const DeclarationFormPage({
    super.key,
    this.initialDeclaration,
    this.initialUser,
    this.repository,
    this.onSave,
  });

  final Declaration? initialDeclaration;
  final AppUser? initialUser;
  final DeclarationRepository? repository;
  final Future<void> Function(Declaration declaration)? onSave;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<DeclarationFormPage> createState() => _DeclarationFormPageState();
}

/// Controla los campos y el flujo del formulario de declaración.
/// Carga los datos del perfil y el período seleccionado.
/// Valida los horarios antes de devolver el borrador al controlador.
class _DeclarationFormPageState extends State<DeclarationFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _idController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _unitController;
  late final TextEditingController _observationsController;
  late final List<_AppointmentDraft> _appointments;
  late final Future<List<Map<String, dynamic>>>? _classroomsFuture;
  late final Future<List<Map<String, dynamic>>>? _periodsFuture;
  String _selectedPeriodId = '';
  String _selectedPeriodName = '';
  Map<String, dynamic>? _selectedPeriod;
  bool _saving = false;

  /// Impide que el profesor altere los nombramientos que recibió del superior.
  /// El resto del formulario, como las observaciones, sigue disponible.
  bool get _assignedScheduleLocked =>
      widget.initialDeclaration?.isSupervisorAssigned == true &&
      widget.initialUser?.role == UserRole.declarant;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _classroomsFuture = widget.repository?.listClassrooms(campusId: widget.initialUser?.campusId, activeOnly: true);
    _periodsFuture = widget.repository?.listPeriods();
    final initial = widget.initialDeclaration;
    _nameController = TextEditingController(text: initial?.ownerName ?? widget.initialUser?.name ?? '');
    _idController = TextEditingController(text: (initial?.identification.isNotEmpty == true) ? initial!.identification : (widget.initialUser?.identification ?? ''));
    _phoneController = TextEditingController(text: (initial?.phone.isNotEmpty == true) ? initial!.phone : (widget.initialUser?.phone ?? ''));
    _emailController = TextEditingController(text: (initial?.email.isNotEmpty == true) ? initial!.email : (widget.initialUser?.email ?? ''));
    final savedUnit = initial?.unit ?? widget.initialUser?.unit ?? '';
    _unitController = TextEditingController(text: savedUnit);
    _observationsController =
        TextEditingController(text: initial?.observations ?? '');
    _appointments = initial == null || initial.appointments.isEmpty
        ? [_AppointmentDraft()]
        : initial.appointments.map(_AppointmentDraft.fromModel).toList();
    if (initial != null) {
      _selectedPeriodId = initial.periodId;
      _selectedPeriodName = initial.period;
    }
    if (_periodsFuture != null) _loadInitialPeriod();
  }

  /// Gestiona la operación new Appointment Draft.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  _AppointmentDraft _newAppointmentDraft() => _AppointmentDraft(
        validFrom: (_selectedPeriod?['startDate'] ?? '').toString().isNotEmpty
            ? (_selectedPeriod?['startDate'] ?? '').toString()
            : null,
        validTo: (_selectedPeriod?['endDate'] ?? '').toString().isNotEmpty
            ? (_selectedPeriod?['endDate'] ?? '').toString()
            : null,
      );

  /// Carga el período académico inicial del formulario.
  /// Obtiene sus fechas y prepara los valores del nombramiento.
  /// Mantiene la vigencia alineada con la configuración administrativa.
  Future<void> _loadInitialPeriod() async {
    try {
      final periods = await _periodsFuture!;
      if (periods.isEmpty || !mounted) return;
      Map<String, dynamic>? selected;
      if (_selectedPeriodId.isNotEmpty) {
        final matches = periods.where((item) => (item['id'] ?? item['periodId'] ?? '').toString() == _selectedPeriodId);
        if (matches.isNotEmpty) selected = matches.first;
      }
      if (selected == null && _selectedPeriodName.isNotEmpty) {
        final matches = periods.where((item) => (item['name'] ?? '').toString() == _selectedPeriodName);
        if (matches.isNotEmpty) selected = matches.first;
      }
      if (selected == null) {
        final open = periods.where((item) => item['active'] == true || item['acceptingDeclarations'] == true).toList();
        if (open.isNotEmpty) selected = open.first;
      }
      if (selected == null && widget.initialDeclaration == null) selected = periods.first;
      if (selected == null) return;
      setState(() => _applyPeriod(selected!, updateDates: widget.initialDeclaration == null));
    } catch (_) {
      // El selector muestra el error si no puede cargar los períodos.
    }
  }

  /// Aplica el período seleccionado a las fechas del nombramiento.
  /// Utiliza las fechas oficiales configuradas por administración.
  /// Mantiene la vigencia relacionada con el ciclo académico.
  void _applyPeriod(Map<String, dynamic> period, {bool updateDates = true}) {
    _selectedPeriod = period;
    _selectedPeriodId = (period['id'] ?? period['periodId'] ?? '').toString();
    _selectedPeriodName = (period['name'] ?? '').toString();
    if (updateDates) {
      final start = (period['startDate'] ?? '').toString();
      final end = (period['endDate'] ?? '').toString();
      for (final appointment in _appointments) {
        appointment.validFrom.text = start;
        appointment.validTo.text = end;
      }
    }
  }

  /// Muestra los períodos disponibles para una declaración nueva.
  /// Limita la selección a los ciclos configurados para recibir declaraciones.
  /// Actualiza las fechas del nombramiento según el período elegido.
  Widget _periodField() {
    if (widget.repository == null) {
      return _field(TextEditingController(text: _selectedPeriodName), 'Período académico', required: true);
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _periodsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
        if (snapshot.hasError) {
          return Text('No se pudieron cargar los períodos académicos: ${snapshot.error}', style: const TextStyle(color: Colors.red));
        }
        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        final initial = widget.initialDeclaration;
        final options = initial == null
            ? all.where((item) => item['active'] == true || item['acceptingDeclarations'] == true).toList()
            : all.toList();
        if (initial != null && !options.any((item) =>
            (initial.periodId.isNotEmpty && (item['id'] ?? item['periodId'] ?? '').toString() == initial.periodId)
            || (item['name'] ?? '').toString() == initial.period) && initial.period.isNotEmpty) {
          options.insert(0, {'id': initial.periodId.isEmpty ? initial.period.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-') : initial.periodId, 'name': initial.period, 'startDate': initial.appointments.isEmpty ? '' : initial.appointments.first.validFrom, 'endDate': initial.appointments.isEmpty ? '' : initial.appointments.first.validTo, 'active': false});
        }
        if (options.isEmpty) {
          return const InputDecorator(
            decoration: InputDecoration(labelText: 'Período académico', border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_month_outlined)),
            child: Text('No hay períodos abiertos. Solicite al administrador que configure uno.'),
          );
        }
        final selectedId = options.any((item) => (item['id'] ?? item['periodId'] ?? '').toString() == _selectedPeriodId)
            ? _selectedPeriodId
            : null;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DropdownButtonFormField<String>(
            value: selectedId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Período académico', border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_month_outlined)),
            hint: const Text('Seleccione el ciclo académico'),
            items: options.map((item) {
              final id = (item['id'] ?? item['periodId'] ?? '').toString();
              return DropdownMenuItem<String>(value: id, child: Text((item['name'] ?? id).toString()));
            }).toList(),
            onChanged: initial != null ? null : (id) {
              if (id == null) return;
              final matches = options.where((item) => (item['id'] ?? item['periodId'] ?? '').toString() == id).toList();
              if (matches.isNotEmpty) setState(() => _applyPeriod(matches.first));
            },
            validator: (value) => value == null || value.isEmpty ? 'Seleccione un período académico.' : null,
          ),
          const SizedBox(height: 7),
          const Text(
            'Las fechas de vigencia se asignan automáticamente según el período académico seleccionado.',
            style: TextStyle(color: AppPalette.muted, fontSize: 11.5),
          ),
        ]);
      },
    );
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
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

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final isVersion = widget.initialDeclaration?.state == 'DEVUELTA';
    final isEditingDraft = widget.initialDeclaration?.state == 'BORRADOR';
    return Scaffold(
      backgroundColor: AppPalette.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        title: Text(
          isVersion
              ? 'Crear nueva versión'
              : isEditingDraft
                  ? 'Editar borrador'
                  : 'Nueva declaración',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: AppPalette.primaryDark,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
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
                  title: 'Período académico',
                  subtitle: 'Seleccione un ciclo habilitado por administración. Las fechas se asignan automáticamente.',
                  child: _periodField(),
                ),
                const SizedBox(height: 16),
                _section(
                  title: '1. Datos del profesor',
                  subtitle: 'Los datos personales, la sede y la unidad son de solo lectura. Administración mantiene esta información en su perfil.',
                  child: Column(
                    children: [
                      _profileField(_nameController, 'Nombre completo'),
                      const SizedBox(height: 12),
                      _profileField(_idController, 'Identificación'),
                      const SizedBox(height: 12),
                      LayoutBuilder(builder: (context, constraints) {
                        final wide = constraints.maxWidth > 580;
                        final phone = _profileField(_phoneController, 'Teléfono');
                        final email = _profileField(_emailController, 'Correo electrónico');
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
                            fillColor: AppPalette.surfaceAlt,
                          ),
                          child: Text(widget.initialUser!.campusName),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _profileField(_unitController, 'Unidad académica o administrativa'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ..._appointments.asMap().entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _appointmentCard(entry.key, entry.value),
                    )),
                if (!_assignedScheduleLocked)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _appointments.add(_newAppointmentDraft())),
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
                      onPressed: _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _saving ? null : _saveDraft,
                      icon: _saving
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(_saving
                          ? 'Validando y guardando...'
                          : isVersion
                              ? 'Guardar nueva versión'
                              : isEditingDraft
                                  ? 'Guardar cambios'
                                  : 'Guardar borrador'),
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

  /// Construye el encabezado informativo de una pantalla o formulario.
  /// Presenta el título y la explicación correspondiente al contexto.
  /// Orienta a la persona usuaria antes de completar las acciones.
  Widget _intro(bool isVersion, bool isEditingDraft) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppPalette.primaryDark,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.primaryDark),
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
              Text(
                _assignedScheduleLocked
                    ? 'El horario fue asignado por su superior y no se puede modificar. Puede completar las observaciones y continuar con la firma.'
                    : 'Complete los datos y todos los bloques horarios. La validación se ejecuta antes de firmar.',
                style: const TextStyle(color: Colors.white70, height: 1.35),
              ),
            ]),
          ),
        ]),
      );

  /// Agrupa un contenido bajo un título y una descripción.
  /// Aplica el estilo común utilizado para las secciones del formulario.
  /// Devuelve un bloque visual coherente con el diseño de la aplicación.
  Widget _section({required String title, required String subtitle, required Widget child}) =>
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppPalette.surfaceBlue,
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppPalette.ink)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: AppPalette.muted, fontSize: 12.5)),
          const SizedBox(height: 16),
          child,
        ]),
      );

  /// Muestra un dato del perfil en un campo de solo lectura.
  /// Evita modificar desde la declaración los datos administrados en el perfil.
  /// Mantiene la información personal vinculada al usuario autenticado.
  Widget _profileField(TextEditingController controller, String label) => TextFormField(
        controller: controller,
        readOnly: true,
        enableInteractiveSelection: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          filled: true,
          fillColor: AppPalette.surfaceAlt,
          suffixIcon: const Icon(Icons.lock_outline, size: 18),
        ),
        validator: (value) => value == null || value.trim().isEmpty
            ? 'Falta $label en su perfil. Solicite a Administración que lo complete antes de continuar.'
            : null,
      );

  /// Construye un campo de formulario con su etiqueta y validación.
  /// Aplica las reglas necesarias para el dato solicitado.
  /// Devuelve el control que se utiliza para capturar información.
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
          if (label == 'Identificación' && value != null && value.isNotEmpty && !RegExp(r'^\d+$').hasMatch(value.trim())) {
            return 'La identificación debe contener únicamente números.';
          }
          if (label == 'Teléfono' && value != null && value.isNotEmpty && !RegExp(r'^\d{8}$').hasMatch(value.trim())) {
            return 'Digite un teléfono costarricense de 8 dígitos.';
          }
          if (label == 'Correo electrónico' && value != null && value.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())) {
            return 'Digite un correo electrónico válido.';
          }
          return null;
        },
      );

  /// Permite seleccionar un aula del catálogo disponible.
  /// Muestra las opciones autorizadas para la sede del profesor.
  /// Asocia el identificador del aula al nombramiento.
  Widget _workplaceField(_AppointmentDraft draft) {
    if (widget.repository == null) {
      return _field(draft.workplace, 'Aula o lugar de trabajo', required: true);
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _classroomsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return InputDecorator(
            decoration: const InputDecoration(labelText: 'Aula', border: OutlineInputBorder()),
            child: Text(
              'No se pudieron cargar las aulas.\n${snapshot.error}',
              style: const TextStyle(color: AppPalette.danger),
            ),
          );
        }
        final rooms = snapshot.data ?? const <Map<String, dynamic>>[];
        final currentName = draft.workplace.text.trim();
        final byId = rooms.where((room) => (room['id'] ?? '').toString() == draft.classroomId).toList();
        final byName = rooms.where((room) => (room['name'] ?? '').toString() == currentName).toList();
        final matchedRoom = byId.isNotEmpty ? byId.first : (byName.isNotEmpty ? byName.first : null);
        final selectedValue = matchedRoom != null
            ? (matchedRoom['id'] ?? '').toString()
            : null;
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
            labelText: 'Aula',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.meeting_room_outlined),
          ),
          hint: Text(options.isEmpty ? 'No hay aulas registradas' : 'Seleccione un aula'),
          items: [
            ...options.map((room) => DropdownMenuItem<String>(
              value: (room['id'] ?? '').toString(),
              child: Text((room['name'] ?? '').toString()),
            )),
          ],
          validator: (value) => value == null || value.trim().isEmpty ? 'Seleccione un aula del catálogo.' : null,
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              final selectedRooms = rooms.where((room) => (room['id'] ?? '').toString() == value).toList();
              if (selectedRooms.isNotEmpty) {
                draft.classroomId = value;
                draft.workplace.text = (selectedRooms.first['name'] ?? '').toString();
              }
            });
          },
        );
      },
    );
  }

  /// Construye la sección visual de un nombramiento.
  /// Agrupa cargo, lugar, jornada, vigencia y bloques horarios.
  /// Permite editar los datos permitidos antes de guardar la declaración.
  Widget _appointmentCard(int index, _AppointmentDraft draft) {
    if (_assignedScheduleLocked) {
      return _readOnlyAppointmentCard(index, draft);
    }
    return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppPalette.surfaceBlue,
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AppPalette.primarySoft, shape: BoxShape.circle),
              child: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppPalette.primary)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '2.${index + 1} Nombramiento',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppPalette.ink),
              ),
            ),
            if (_appointments.length > 1)
              IconButton(
                tooltip: 'Eliminar nombramiento',
                onPressed: () => setState(() {
                  _appointments.removeAt(index).dispose();
                }),
                icon: const Icon(Icons.delete_outline, color: AppPalette.danger),
              ),
          ]),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth > 600;
            final workplace = _workplaceField(draft);
            final position = _field(draft.position, 'Cargo o categoría', required: true);
            if (!wide) return Column(children: [workplace, const SizedBox(height: 12), position]);
            return Row(children: [Expanded(child: workplace), const SizedBox(width: 12), Expanded(child: position)]);
          }),
          const SizedBox(height: 12),
          _field(
            draft.expectedHours,
            'Jornada esperada (horas/semana)',
            required: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 18),
          const Divider(),
          Row(children: [
            const Icon(Icons.schedule, size: 20, color: AppPalette.primary),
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
  }

  /// Presenta el nombramiento asignado sin controles de edición.
  /// El profesor puede revisar el curso, el aula y cada bloque horario.
  /// Conserva los datos originales mientras completa su declaración.
  Widget _readOnlyAppointmentCard(int index, _AppointmentDraft draft) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppPalette.surfaceBlue,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('2.${index + 1} Nombramiento asignado', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppPalette.ink)),
          const SizedBox(height: 12),
          _readOnlyValue('Curso / aula', [draft.courseCode, draft.courseName, draft.workplace.text].where((value) => value.trim().isNotEmpty).join(' · ')),
          _readOnlyValue('Cargo o categoría', draft.position.text),
          _readOnlyValue('Jornada esperada', '${draft.expectedHours.text} h/semana'),
          _readOnlyValue('Vigencia', '${draft.validFrom.text} - ${draft.validTo.text}'),
          const SizedBox(height: 10),
          const Text('Horario asignado', style: TextStyle(fontWeight: FontWeight.w700, color: AppPalette.ink)),
          const SizedBox(height: 6),
          ...draft.blocks.map((block) => Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text('${block.day} · ${_formatTime(block.start)}–${_formatTime(block.end)}${block.institution.trim().isEmpty ? '' : ' · ${block.institution}'}', style: const TextStyle(color: AppPalette.text, fontSize: 12.5)),
          )),
          const SizedBox(height: 5),
          const Text('Este horario fue establecido por el superior jerárquico y no puede editarse ni eliminarse desde el perfil del profesor.', style: TextStyle(color: AppPalette.muted, fontSize: 11.5)),
        ]),
      );

  Widget _readOnlyValue(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppPalette.muted, fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(value.isEmpty ? 'No indicado' : value, style: const TextStyle(color: AppPalette.text, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ]),
      );

  /// Gestiona la operación date Field.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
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

  /// Muestra los controles para configurar un bloque horario.
  /// Permite seleccionar el día y las horas del intervalo.
  /// Entrega los valores que se validan al guardar el formulario.
  Widget _blockRow(int appointmentIndex, _AppointmentDraft appointment, int blockIndex, _BlockDraft block) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppPalette.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppPalette.border),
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
                  icon: const Icon(Icons.close, color: AppPalette.danger),
                ),
            ],
          ),
        ),
      );

  /// Permite elegir la hora inicial o final de un bloque.
  /// Abre el selector de hora y conserva la opción seleccionada.
  /// Actualiza el intervalo que se utilizará en la validación.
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

  /// Valida el formulario y prepara el borrador para guardar.
  /// Comprueba los campos obligatorios y las reglas de horario.
  /// Devuelve la declaración al controlador cuando no hay errores bloqueantes.
  Future<void> _saveDraft() async {
    if (_saving || !_formKey.currentState!.validate()) return;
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
        isExternal: false,
        classroomId: draft.classroomId,
        courseId: draft.courseId,
        courseCode: draft.courseCode,
        courseName: draft.courseName,
        group: draft.group,
        blocks: draft.blocks.map((block) => ScheduleBlock(
          day: block.day,
          startTime: _formatTime(block.start),
          endTime: _formatTime(block.end),
          institution: block.institution.trim(),
        )).toList(),
      ));
    }

    final validation = ValidationService().validate(appointments);
    if (!validation.isValid) {
      var message = validation.errors.first;
      for (final error in validation.errors) {
        if (error.contains('máximo de 10 horas')) {
          message = error;
          break;
        }
      }
      _showMessage(message, isError: true);
      return;
    }

    final declaration = Declaration(
      id: widget.initialDeclaration?.id ?? 'draft',
      ownerUid: widget.initialDeclaration?.ownerUid ?? widget.initialUser?.uid ?? '',
      ownerName: _nameController.text.trim(),
      identification: _idController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
      unit: _unitController.text.trim(),
      period: _selectedPeriodName.isNotEmpty
          ? _selectedPeriodName
          : (widget.initialDeclaration?.period ?? ''),
      periodId: _selectedPeriodId.isNotEmpty
          ? _selectedPeriodId
          : (widget.initialDeclaration?.periodId ?? ''),
      state: 'BORRADOR',
      version: widget.initialDeclaration?.version ?? 1,
      createdAt: widget.initialDeclaration?.createdAt ?? '',
      updatedAt: DateTime.now().toIso8601String(),
      currentResponsible: 'Profesor',
      supervisorUid: widget.initialDeclaration?.supervisorUid ?? widget.initialUser?.supervisorUid ?? '',
      campusId: widget.initialDeclaration?.campusId ?? widget.initialUser?.campusId ?? '',
      appointments: appointments,
      observations: _observationsController.text.trim(),
      returnObservation: widget.initialDeclaration?.returnObservation ?? '',
      signatures: const [],
      events: const [],
      versionHistory: widget.initialDeclaration?.versionHistory ?? const [],
    );

    setState(() => _saving = true);
    try {
      // El controlador realiza la validación final y persiste el borrador. La
      // pantalla solo se cierra cuando esa operación completa sin excepciones.
      if (widget.onSave != null) {
        await widget.onSave!(declaration);
      } else if (widget.repository != null) {
        await widget.repository!.validateClassroomAvailability(
          appointments: appointments,
          campusId: declaration.campusId,
          ownerUid: declaration.ownerUid,
          declarationId: widget.initialDeclaration?.id ?? '',
          periodId: declaration.periodId,
          periodName: declaration.period,
          supervisorUid: declaration.supervisorUid,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(declaration);
    } catch (error) {
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Exception: ', ''), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Muestra un mensaje temporal sobre el resultado de una acción.
  /// Distingue los avisos informativos de los errores.
  /// Permite comunicar lo ocurrido sin modificar el contenido del trámite.
  void _showMessage(String value, {bool isError = false}) {
    AppMessage.show(context, value, isError: isError);
  }

  /// Convierte una fecha en el formato año-mes-día.
  /// Completa con ceros los meses y días de un solo dígito.
  /// Devuelve el texto usado en los campos de vigencia.
  String _dateString(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  /// Formatea una hora con dos dígitos para horas y minutos.
  /// Mantiene una representación uniforme de los bloques horarios.
  /// Devuelve el texto que se muestra y se guarda en la declaración.
  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

/// Mantiene los valores editables de un nombramiento en el formulario.
/// Agrupa lugar, cargo, jornada, vigencia y bloques temporales.
/// Permite convertir los campos de entrada al modelo de la declaración.
class _AppointmentDraft {
  /// Crea una instancia de _AppointmentDraft.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  _AppointmentDraft({
    String workplace = '',
    String position = '',
    String expectedHours = '3',
    String? validFrom,
    String? validTo,
    String classroomId = '',
    String courseId = '',
    String courseCode = '',
    String courseName = '',
    String group = '',
    List<_BlockDraft>? blocks,
  })  : workplace = TextEditingController(text: workplace),
        position = TextEditingController(text: position),
        expectedHours = TextEditingController(text: expectedHours),
        validFrom = TextEditingController(text: validFrom ?? _today()),
        validTo = TextEditingController(text: validTo ?? _nextYear()),
        classroomId = classroomId,
        courseId = courseId,
        courseCode = courseCode,
        courseName = courseName,
        group = group,
        blocks = blocks ?? [_BlockDraft()];

  final TextEditingController workplace;
  final TextEditingController position;
  final TextEditingController expectedHours;
  final TextEditingController validFrom;
  final TextEditingController validTo;
  String classroomId;
  String courseId;
  String courseCode;
  String courseName;
  String group;
  final List<_BlockDraft> blocks;

  /// Crea un borrador de edición a partir de un modelo existente.
  /// Copia los datos guardados en los controles del formulario.
  /// Permite modificar el contenido conservando sus valores iniciales.
  factory _AppointmentDraft.fromModel(Appointment appointment) => _AppointmentDraft(
        workplace: appointment.workplace,
        position: appointment.position,
        expectedHours: appointment.expectedWeeklyHours.toString(),
        validFrom: appointment.validFrom,
        validTo: appointment.validTo,
        classroomId: appointment.classroomId,
        courseId: appointment.courseId,
        courseCode: appointment.courseCode,
        courseName: appointment.courseName,
        group: appointment.group,
        blocks: appointment.blocks.map(_BlockDraft.fromModel).toList(),
      );

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  void dispose() {
    workplace.dispose();
    position.dispose();
    expectedHours.dispose();
    validFrom.dispose();
    validTo.dispose();
  }

  /// Obtiene la fecha actual con el formato usado por el formulario.
  /// Extrae año, mes y día del reloj del dispositivo.
  /// Devuelve la fecha inicial predeterminada cuando corresponde.
  static String _today() {
    final value = DateTime.now();
    return '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  }

  /// Calcula una fecha equivalente para el año siguiente.
  /// Conserva el mes y el día actuales en el formato requerido.
  /// Devuelve la fecha predeterminada de finalización.
  static String _nextYear() {
    final value = DateTime.now();
    final year = value.year + 1;
    return '$year-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  }
}

/// Mantiene los datos editables de un bloque horario.
/// Representa el día, las horas y la institución asociada.
/// Permite crear o editar intervalos antes de guardarlos.
class _BlockDraft {
  /// Crea una instancia de _BlockDraft.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  _BlockDraft({this.day = 'Lunes', this.start = const TimeOfDay(hour: 8, minute: 0), this.end = const TimeOfDay(hour: 11, minute: 0), this.institution = ''});

  String day;
  TimeOfDay start;
  TimeOfDay end;
  String institution;

  /// Crea un borrador de edición a partir de un modelo existente.
  /// Copia los datos guardados en los controles del formulario.
  /// Permite modificar el contenido conservando sus valores iniciales.
  factory _BlockDraft.fromModel(ScheduleBlock block) => _BlockDraft(
        day: block.day,
        start: _parseTime(block.startTime),
        end: _parseTime(block.endTime),
        institution: block.institution,
      );

  /// Convierte el texto de una hora en un valor de hora seleccionable.
  /// Comprueba el formato y utiliza valores seguros cuando no es válido.
  /// Devuelve el dato utilizado por el formulario.
  static TimeOfDay _parseTime(String value) {
    final parts = value.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 8, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 8,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }
}

/// Muestra las reglas principales que debe cumplir un horario.
/// Recuerda los límites institucionales y la validación de jornada.
/// Ayuda a prevenir errores durante la captura de datos.
class _RuleNotice extends StatelessWidget {
  /// Crea una instancia de _RuleNotice.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _RuleNotice();

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppPalette.warningSoft,
          border: Border.all(color: AppPalette.warningSoft),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, color: AppPalette.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Reglas automáticas: los bloques deben estar entre 07:00 y 20:00, no pueden traslaparse ni invadir el descanso de 12:00 a 13:00, y el máximo declarado por día es de 10 horas. La jornada esperada debe coincidir con la suma semanal de los bloques. Al admitir de lunes a sábado, el límite diario implica un máximo teórico de 60 horas semanales.',
              style: TextStyle(color: AppPalette.warning, height: 1.4),
            ),
          ),
        ]),
      );
}
