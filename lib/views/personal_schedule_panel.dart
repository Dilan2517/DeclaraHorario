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
    _loadDefaultPeriod();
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.border),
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
                          Text('Seleccione un ciclo para consultar sus nombramientos y bloques horarios.', style: TextStyle(color: AppPalette.muted, fontSize: 11.5)),
                        ],
                      ),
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
                const Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _ScheduleLegend(color: AppPalette.scheduleFree, label: 'Sin bloque'),
                    _ScheduleLegend(color: AppPalette.scheduleDeclared, label: 'Horario declarado'),
                    _ScheduleLegend(color: AppPalette.scheduleBreak, label: 'Descanso'),
                  ],
                ),
                const SizedBox(height: 12),
                if (declarations.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No hay declaraciones de horario para este período. Cree una declaración desde el botón “Nueva declaración”.', style: TextStyle(color: AppPalette.muted, fontSize: 12)),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: 940,
                    child: _buildTable(declarations),
                  ),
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
  Widget _buildTable(List<Declaration> declarations) {
    final rows = <TableRow>[
      TableRow(children: [
        _header('Horario'),
        ..._days.map(_header),
      ]),
    ];
    for (var hour = 7; hour < 20; hour++) {
      rows.add(TableRow(children: [
        _timeCell(hour),
        ..._days.map((day) => _slotCell(declarations, day, hour)),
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
  Widget _slotCell(List<Declaration> declarations, String day, int hour) {
    if (hour == 12) {
      return Container(
        height: 45,
        alignment: Alignment.center,
        color: AppPalette.scheduleBreak,
        child: const Text('Descanso', style: TextStyle(color: AppPalette.scheduleBreakText, fontSize: 10)),
      );
    }
    final start = hour * 60;
    final end = (hour + 1) * 60;
    final entries = <String>[];
    for (final declaration in declarations) {
      for (final appointment in declaration.appointments) {
        for (final block in appointment.blocks) {
          final blockStart = _minutes(block.startTime);
          final blockEnd = _minutes(block.endTime);
          if (block.day == day && blockStart >= 0 && blockEnd > blockStart && start < blockEnd && end > blockStart) {
            final location = appointment.workplace.trim().isEmpty ? 'Nombramiento' : appointment.workplace.trim();
            final exactHours = '${block.startTime}–${block.endTime}';
            final label = '$location\n$exactHours';
            if (!entries.contains(label)) entries.add(label);
          }
        }
      }
    }
    if (entries.isEmpty) {
      return Container(
        height: 48,
        alignment: Alignment.center,
        color: AppPalette.scheduleFree,
        child: const Text('Libre', style: TextStyle(color: AppPalette.scheduleFreeText, fontSize: 10.5)),
      );
    }
    return Container(
      height: 48,
      padding: const EdgeInsets.all(3),
      alignment: Alignment.center,
      color: AppPalette.scheduleDeclared,
      child: Text(
        entries.take(2).join('\n'),
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppPalette.scheduleDeclaredText, fontSize: 8.5, height: 1.1),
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
