import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../controllers/app_controller.dart';
import '../core/app_theme.dart';
import '../core/status_labels.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/pdf_service.dart';
import '../widgets/app_message.dart';
import 'declaration_form_page.dart';

/// Presenta el detalle de una declaración y sus acciones disponibles.
/// Organiza los datos, el seguimiento, las versiones y las firmas.
/// Respeta el rol y el estado del trámite al mostrar operaciones.
class DeclarationDetailDialog extends StatefulWidget {
  /// Crea una instancia de DeclarationDetailDialog.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const DeclarationDetailDialog({
    super.key,
    required this.controller,
    required this.declaration,
  });

  final AppController controller;
  final Declaration declaration;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<DeclarationDetailDialog> createState() => _DeclarationDetailDialogState();
}

/// Administra las pestañas y acciones del detalle de una declaración.
/// Coordina validación, firmas, devolución, eliminación y generación del PDF.
/// Actualiza o cierra la vista según el resultado de cada operación.
class _DeclarationDetailDialogState extends State<DeclarationDetailDialog> {
  /// Obtiene el valor calculado de controller.
  /// Consulta el estado o los datos que corresponden al objeto actual.
  /// Expone la información sin modificar los campos originales.
  AppController get controller => widget.controller;
  final PdfService _pdfService = PdfService();
  bool _working = false;

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final declaration = _currentDeclaration();
    final user = controller.user;
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: math.min(1000.0, size.width - 28.0).toDouble(),
        height: math.min(850.0, size.height - 28.0).toDouble(),
        child: user == null
            ? const Center(child: Text('La sesión finalizó.'))
            : DefaultTabController(
                length: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: double.infinity, child: _header(declaration)),
                    const Divider(height: 1),
                    Material(
                      color: AppPalette.primarySoft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        child: TabBar(
                        isScrollable: true,
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: AppPalette.primary,
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: const [BoxShadow(color: Color(0x22003B66), blurRadius: 8, offset: Offset(0, 3))],
                        ),
                        labelColor: Colors.white,
                        unselectedLabelColor: AppPalette.primaryDark,
                        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                        tabs: [
                          Tab(icon: Icon(Icons.description_outlined, size: 18), text: 'Declaración'),
                          Tab(icon: Icon(Icons.timeline, size: 18), text: 'Seguimiento'),
                          Tab(icon: Icon(Icons.history, size: 18), text: 'Versiones y firmas'),
                        ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: TabBarView(children: [
                        _declarationTab(declaration),
                        _timelineTab(declaration),
                        _versionsTab(declaration),
                      ]),
                    ),
                    const Divider(height: 1),
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (_working) const LinearProgressIndicator(minHeight: 2),
                          if (_working) const SizedBox(height: 8),
                          _buildActions(declaration, user),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<T?> _showDialogAndWait<T>(WidgetBuilder builder) async {
    ModalRoute<dynamic>? dialogRoute;
    final result = await showDialog<T>(
      context: context,
      builder: (dialogContext) {
        dialogRoute ??= ModalRoute.of(dialogContext);
        return builder(dialogContext);
      },
    );
    if (dialogRoute != null) await dialogRoute!.completed;
    return result;
  }

  /// Gestiona la operación run After Close.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _runAfterClose(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final navigator = Navigator.of(context);
    final detailRoute = ModalRoute.of(context);
    navigator.pop();
    if (detailRoute != null) await detailRoute.completed;
    try {
      await action();
      AppMessage.showOnMessenger(
        messenger,
        successMessage,
        width: screenWidth >= 500 ? 380 : null,
      );
    } catch (error) {
      AppMessage.showOnMessenger(
        messenger,
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
        width: screenWidth >= 500 ? 380 : null,
      );
    }
  }

  // Encabezado con estado y barra de pestañas más panel de detalle.
  /// Gestiona la operación header.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _header(Declaration declaration) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(22, 18, 18, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(color: AppPalette.primarySoft, borderRadius: BorderRadius.circular(13)),
          child: const Icon(Icons.assignment_outlined, color: AppPalette.primary, size: 24),
        ),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(declaration.appointments.isEmpty ? 'Declaración jurada' : declaration.appointments.first.workplace,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppPalette.ink)),
          const SizedBox(height: 4),
          Text('${declaration.ownerName} · Versión ${declaration.version} · ${declaration.unit}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
          const SizedBox(height: 7),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DeclarationStatusChip(state: declaration.state, compact: true),
            Text('Responsable: ${declaration.currentResponsible}', style: const TextStyle(fontSize: 10, color: AppPalette.muted)),
          ]),
        ])),
        IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
      ]),
    );
  }

  /// Gestiona la operación current Declaration.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Declaration _currentDeclaration() {
    for (final item in controller.declarations) {
      if (item.id == widget.declaration.id) return item;
    }
    return widget.declaration;
  }

  /// Construye la pestaña con los datos de la declaración.
  /// Organiza los datos personales, nombramientos y horarios.
  /// Presenta el contenido del trámite en modo de consulta o revisión.
  Widget _declarationTab(Declaration declaration) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _sectionCard(
            title: 'Datos del profesor',
            icon: Icons.person_outline,
            child: Wrap(
              spacing: 24,
              runSpacing: 15,
              children: [
                _detailField('Nombre completo', declaration.ownerName),
                _detailField('Identificación', declaration.identification),
                _detailField('Teléfono', declaration.phone),
                _detailField('Correo', declaration.email),
                _detailField('Unidad', declaration.unit),
                _detailField('Período', declaration.period),
                _detailField('Última actualización', _dateTimeLabel(declaration.updatedAt)),
                _detailField('Responsable actual', declaration.currentResponsible),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Nombramientos y horarios',
            icon: Icons.schedule,
            child: declaration.appointments.isEmpty
                ? const Text('No hay nombramientos registrados.')
                : Column(
                    children: declaration.appointments.asMap().entries.map((entry) {
                      final appointment = entry.value;
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppPalette.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppPalette.border),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${entry.key + 1}. ${appointment.workplace}${appointment.isExternal ? ' · Otra institución' : ''}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppPalette.ink)),
                          const SizedBox(height: 8),
                          Wrap(spacing: 24, runSpacing: 8, children: [
                            _detailField('Cargo o categoría', appointment.position),
                            _detailField('Jornada esperada', '${appointment.expectedWeeklyHours} h/semana'),
                            _detailField('Vigencia', '${appointment.validFrom} - ${appointment.validTo}'),
                          ]),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              headingRowHeight: 34,
                              dataRowMinHeight: 35,
                              dataRowMaxHeight: 44,
                              columnSpacing: 24,
                              columns: const [
                                DataColumn(label: Text('Día')),
                                DataColumn(label: Text('Inicio')),
                                DataColumn(label: Text('Fin')),
                                DataColumn(label: Text('Institución')),
                              ],
                              rows: appointment.blocks.map((block) => DataRow(cells: [
                                DataCell(Text(block.day)),
                                DataCell(Text(block.startTime)),
                                DataCell(Text(block.endTime)),
                                DataCell(Text(block.institution.isEmpty ? appointment.workplace : block.institution)),
                              ])).toList(),
                            ),
                          ),
                        ]),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Observaciones',
            icon: Icons.notes_outlined,
            child: Text(declaration.observations.isEmpty ? 'Sin observaciones.' : declaration.observations,
                style: const TextStyle(height: 1.5, color: AppPalette.text)),
          ),
          if (declaration.returnObservation.isNotEmpty) ...[
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Observación de devolución',
              icon: Icons.assignment_return_outlined,
              child: Text(declaration.returnObservation, style: const TextStyle(color: AppPalette.warning, height: 1.45)),
            ),
          ],
        ],
      );

  /// Construye la pestaña de seguimiento del trámite.
  /// Ordena los eventos y muestra actor, fecha, estados y observaciones.
  /// Presenta los estados con etiquetas legibles para la persona usuaria.
  Widget _timelineTab(Declaration declaration) {
    final events = declaration.events.reversed.toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Historial del trámite', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppPalette.ink)),
        const SizedBox(height: 7),
        const Text('Los eventos se muestran del más reciente al más antiguo.', style: TextStyle(fontSize: 11, color: AppPalette.muted)),
        const SizedBox(height: 18),
        if (events.isEmpty) const Text('No hay actividad registrada.'),
        ...events.asMap().entries.map((entry) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 38,
            child: Column(children: [
              Container(width: 28, height: 28, decoration: const BoxDecoration(color: AppPalette.primarySoft, shape: BoxShape.circle), child: const Icon(Icons.check, color: AppPalette.primary, size: 16)),
              if (entry.key < events.length - 1) Container(width: 2, height: 56, color: AppPalette.primarySoft),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppPalette.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entry.value.event, style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink, fontSize: 13)),
                const SizedBox(height: 5),
                Text('${entry.value.userName} · ${_dateTimeLabel(entry.value.dateTime)} · Versión ${entry.value.version}', style: const TextStyle(fontSize: 10.5, color: AppPalette.muted)),
                if (entry.value.previousState.isNotEmpty || entry.value.newState.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  DeclarationStatusTransition(
                    previousState: entry.value.previousState,
                    newState: entry.value.newState,
                    compact: true,
                  ),
                ],
                if (entry.value.observation.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(entry.value.observation, style: const TextStyle(fontSize: 11.5, height: 1.4, color: AppPalette.text)),
                ],
              ]),
            ),
          ),
        ])),
      ],
    );
  }

  /// Construye la pestaña de versiones y firmas.
  /// Muestra las versiones conservadas y las firmas asociadas.
  /// Permite verificar qué contenido corresponde a cada versión.
  Widget _versionsTab(Declaration declaration) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _sectionCard(
            title: 'Versión activa',
            icon: Icons.description_outlined,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Versión ${declaration.version}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppPalette.ink)),
                  DeclarationStatusChip(state: declaration.state, compact: true),
                ],
              ),
              const SizedBox(height: 6),
              Text('Creada: ${_dateTimeLabel(declaration.createdAt)}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
              Text('Última actualización: ${_dateTimeLabel(declaration.updatedAt)}', style: const TextStyle(fontSize: 11, color: AppPalette.muted)),
            ]),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Versiones anteriores (solo lectura)',
            icon: Icons.history,
            child: declaration.versionHistory.isEmpty
                ? const Text('No hay versiones anteriores. Al corregir una declaración devuelta, se conservará aquí la versión previa.')
                : Column(children: declaration.versionHistory.reversed.map((version) {
                    final number = (version['version'] as num?)?.toInt() ?? 0;
                    final state = (version['state'] ?? '').toString();
                    final updatedAt = (version['updatedAt'] ?? version['createdAt'] ?? '').toString();
                    final oldSignatures = (version['signatures'] as List?) ?? const [];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(backgroundColor: AppPalette.primarySoft, child: Icon(Icons.lock_outline, color: AppPalette.primary, size: 19)),
                      title: Wrap(
                        spacing: 8,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Versión $number', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                          DeclarationStatusChip(state: state, compact: true),
                        ],
                      ),
                      subtitle: Text('Actualización: ${_dateTimeLabel(updatedAt)} · ${oldSignatures.length} firma(s) asociada(s)', style: const TextStyle(fontSize: 10.5)),
                    );
                  }).toList()),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            title: 'Firmas de la versión activa',
            icon: Icons.draw_outlined,
            child: declaration.signatures.isEmpty
                ? const Text('Todavía no hay firmas en esta versión.')
                : Column(children: declaration.signatures.map((signature) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(backgroundColor: AppPalette.successSoft, child: Icon(Icons.verified_user_outlined, color: AppPalette.success, size: 18)),
                    title: Text(signature.kind == 'declarant' ? 'Profesor: ${signature.name}' : 'Superior jerárquico: ${signature.name}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    subtitle: Text('${_dateTimeLabel(signature.dateTime)} · Versión ${signature.version}\nID: ${signature.signatureId}\nSHA-256: ${signature.hash}', style: const TextStyle(fontSize: 10, height: 1.5)),
                  )).toList()),
          ),
          const SizedBox(height: 10),
          const Text('Nota: estas firmas son confirmaciones internas con usuario, fecha, versión e huella. No se presentan como firma digital certificada.', style: TextStyle(fontSize: 10.5, height: 1.45, color: AppPalette.muted)),
        ],
      );

  /// Gestiona la operación section Card.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _sectionCard({required String title, required IconData icon, required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 19, color: AppPalette.primary), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppPalette.ink))]),
          const SizedBox(height: 13),
          child,
        ]),
      );

  /// Gestiona la operación detail Field.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _detailField(String label, String value) => SizedBox(
        width: 205,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppPalette.muted, fontSize: 10)),
          const SizedBox(height: 3),
          Text(value.isEmpty ? 'No indicado' : value, style: const TextStyle(color: AppPalette.text, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );

  /// Formatea una fecha y hora para presentarla en la interfaz.
  /// Interpreta el texto de fecha almacenado en el trámite.
  /// Devuelve una etiqueta legible para el historial o el detalle.
  String _dateTimeLabel(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? 'Sin fecha' : value;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  /// Gestiona la operación build Actions.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _buildActions(Declaration declaration, AppUser user) {
    final actions = <Widget>[];
    final isOwner = declaration.ownerUid == user.uid;
    if (isOwner && declaration.state == 'BORRADOR') {
      // Las declaraciones que crea el superior no se editan desde el perfil docente.
      // El profesor puede revisar y validar el horario asignado para continuar con la firma.
      if (!declaration.isSupervisorAssigned) {
        actions.add(_action(Icons.edit_note, 'Completar declaración', () => _editDraft(declaration)));
      }
      actions.add(_action(Icons.rule, 'Validar horario', () => _validate(declaration), primary: true));
    }
    if (isOwner && declaration.state == 'VALIDADA') {
      actions.add(_action(Icons.draw_outlined, 'Preparar firma', () => _runAfterClose(() => controller.requestDeclarantSignature(declaration), successMessage: 'Declaración preparada para la firma.'), primary: true));
    }
    if (isOwner && declaration.state == 'PENDIENTE_FIRMA_DECLARANTE') {
      actions.add(_action(Icons.verified_outlined, 'Firmar bajo juramento', () => _confirmDeclarantSignature(declaration), primary: true));
    }
    if (isOwner && declaration.state == 'FIRMADA_POR_DECLARANTE') {
      actions.add(_action(Icons.send_outlined, 'Enviar al superior', () => _runAfterClose(() => controller.sendToSupervisor(declaration), successMessage: 'Declaración enviada al superior.'), primary: true));
    }
    if (user.role == UserRole.supervisor && declaration.state == 'PENDIENTE_FIRMA_SUPERIOR') {
      actions.add(_action(Icons.draw, 'Aprobar, firmar y enviar', () => _confirmSupervisorSignature(declaration), primary: true));
      actions.add(_action(Icons.assignment_return_outlined, 'Devolver', () => _returnForCorrection(declaration)));
    }
    if (user.role == UserRole.supervisor && declaration.state == 'FIRMADA_POR_SUPERIOR') {
      actions.add(_action(Icons.forward_to_inbox_outlined, 'Enviar a RR. HH.', () => _runAfterClose(() => controller.sendToHr(declaration), successMessage: 'Declaración enviada a Recursos Humanos.'), primary: true));
    }
    if ((user.role == UserRole.hr || user.role == UserRole.admin) && declaration.state == 'ENVIADA_A_RRHH') {
      actions.add(_action(Icons.move_to_inbox_outlined, 'Registrar recepción', () => _runAfterClose(() => controller.receiveByHr(declaration), successMessage: 'Recepción registrada.'), primary: true));
    }
    if ((user.role == UserRole.hr || user.role == UserRole.admin) && declaration.state == 'RECIBIDA_RRHH') {
      actions.add(_action(Icons.check_circle_outline, 'Finalizar trámite', () => _runAfterClose(() => controller.finalizeDeclaration(declaration), successMessage: 'Trámite finalizado.'), primary: true));
    }
    if (isOwner && declaration.state == 'DEVUELTA' && !declaration.isSupervisorAssigned) {
      actions.add(_action(Icons.edit_document, 'Corregir / nueva versión', () => _newVersion(declaration), primary: true));
    }
    if (isOwner && user.role != UserRole.declarant && _canDeleteDeclaration(declaration)) {
      actions.add(_action(Icons.delete_outline, 'Eliminar declaración', () => _confirmDeleteDeclaration(declaration)));
    }
    if (user.role == UserRole.admin && !['FINALIZADA', 'ANULADA'].contains(declaration.state)) {
      actions.add(_action(Icons.block, 'Anular', () => _cancel(declaration)));
    }
    actions.add(_action(Icons.picture_as_pdf_outlined, 'Generar PDF', () => _generatePdf(declaration)));
    if (declaration.state == 'FINALIZADA' && (user.role == UserRole.hr || user.role == UserRole.admin)) {
      actions.add(_action(Icons.cloud_upload_outlined, 'PDF final / nube', () => _generatePdf(declaration, uploadFinal: true)));
    }

    return Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: actions);
  }

  /// Comprueba si el usuario puede eliminar el trámite actual.
  /// Considera la propiedad y los estados en los que la eliminación está permitida.
  /// Devuelve si la acción debe aparecer habilitada.
  bool _canDeleteDeclaration(Declaration declaration) => const {
    'BORRADOR',
    'VALIDADA',
    'PENDIENTE_FIRMA_DECLARANTE',
    'FIRMADA_POR_DECLARANTE',
    'DEVUELTA',
  }.contains(declaration.state);

  /// Pide confirmación antes de eliminar una declaración permitida.
  /// Muestra el alcance de la acción antes de continuar.
  /// Ejecuta la eliminación solo cuando la persona confirma.
  Future<void> _confirmDeleteDeclaration(Declaration declaration) async {
    final confirmed = await _showDialogAndWait<bool>(
      (dialogContext) => AlertDialog(
        title: const Text('Eliminar declaración'),
        content: const Text(
          'Esta acción eliminará la declaración y su historial del trámite. '
          'Las reservas temporales asociadas se liberarán. Solo puedes hacerlo '
          'antes de enviar al superior o cuando la declaración haya sido devuelta. '
          'No se puede deshacer. ¿Deseas continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Conservar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Eliminar definitivamente'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runAfterClose(
      () => controller.deleteUnsubmittedDeclaration(declaration),
      successMessage: 'Declaración eliminada y reservas temporales liberadas.',
    );
  }

  /// Gestiona la operación action.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _action(IconData icon, String label, VoidCallback onPressed, {bool primary = false}) => primary
      ? FilledButton.icon(onPressed: _working ? null : onPressed, icon: Icon(icon, size: 17), label: Text(label))
      : OutlinedButton.icon(onPressed: _working ? null : onPressed, icon: Icon(icon, size: 17), label: Text(label));

  /// Gestiona la operación validate.
  /// Prepara o transforma los valores que necesita la presentación.
  /// Devuelve el texto, color o dato visual utilizado por la interfaz.
  Future<void> _validate(Declaration declaration) async {
    setState(() => _working = true);
    try {
      final result = await controller.validateDeclaration(declaration);
      if (!mounted) return;
      await _showDialogAndWait<void>(
        (dialogContext) => AlertDialog(
          title: Row(children: [
            Icon(result.isValid ? Icons.check_circle_outline : Icons.error_outline, color: result.isValid ? AppPalette.success : AppPalette.danger),
            const SizedBox(width: 9),
            Expanded(child: Text(result.isValid ? 'Validación completada' : 'Se encontraron errores')),
          ]),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total semanal declarado: ${result.totalWeeklyHours.toStringAsFixed(1)} horas.'),
              const SizedBox(height: 12),
              if (result.errors.isNotEmpty) ...[
                const Text('Errores que debe corregir', style: TextStyle(fontWeight: FontWeight.bold, color: AppPalette.danger)),
                const SizedBox(height: 6),
                ...result.errors.map((message) => _bullet(message, AppPalette.danger)),
              ],
              if (result.warnings.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text('Advertencias de jornada', style: TextStyle(fontWeight: FontWeight.bold, color: AppPalette.warning)),
                const SizedBox(height: 6),
                ...result.warnings.map((message) => _bullet(message, AppPalette.warning)),
              ],
              if (result.isValid) ...[
                const SizedBox(height: 7),
                const Text('La declaración pasó las reglas bloqueantes. Puede continuar con la firma.', style: TextStyle(color: AppPalette.success)),
              ],
            ])),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cerrar'))],
        ),
      );
    } catch (error) {
      if (mounted) {
        AppMessage.show(context, error.toString().replaceFirst('Exception: ', ''), isError: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Gestiona la operación bullet.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Widget _bullet(String message, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: color)),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5, height: 1.4))),
        ]),
      );

  /// Solicita la aceptación explícita de la declaración bajo juramento.
  /// Presenta el texto que la persona declarante debe confirmar.
  /// Devuelve si la firma puede continuar.
  Future<void> _confirmDeclarantSignature(Declaration declaration) async {
    bool confirmed = false;
    final accepted = await _showDialogAndWait<bool>(
      (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Declaración bajo juramento'),
        content: SizedBox(width: 520, child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Declaro bajo juramento que los datos personales, nombramientos y horarios consignados son verdaderos y completos. Comprendo que la firma registrada es una confirmación interna del sistema y no una firma digital certificada.', style: TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: confirmed,
            onChanged: (value) => setDialogState(() => confirmed = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('He leído y acepto la declaración bajo juramento.'),
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: confirmed ? () => Navigator.of(dialogContext).pop(true) : null, child: const Text('Confirmar firma')),
        ],
      )),
    );
    if (accepted == true) {
      await _runAfterClose(
        () => controller.signAsDeclarant(declaration),
        successMessage: 'Declaración firmada por el profesor.',
      );
    }
  }

  /// Solicita confirmación antes de que el superior apruebe y firme.
  /// Explica la acción que realizará sobre la declaración asignada.
  /// Devuelve si se debe continuar con la firma.
  Future<void> _confirmSupervisorSignature(Declaration declaration) async {
    final accepted = await _showDialogAndWait<bool>(
      (dialogContext) => AlertDialog(
        title: const Text('Aprobar declaración'),
        content: const Text('Al confirmar, quedará registrada su firma interna y la declaración será enviada automáticamente a la bandeja de recepción de RR. HH.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Aprobar, firmar y enviar')),
        ],
      ),
    );
    if (accepted == true) {
      await _runAfterClose(
        () => controller.signAsSupervisor(declaration),
        successMessage: 'Declaración aprobada, firmada y enviada a Recursos Humanos.',
      );
    }
  }

  /// Gestiona la operación return For Correction.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _returnForCorrection(Declaration declaration) async {
    final observation = await _showDialogAndWait<String>(
      (dialogContext) => const _TextInputPromptDialog(
        title: 'Devolver para corrección',
        fieldLabel: 'Motivo de la devolución',
        hintText: 'Explique qué debe corregirse...',
        confirmLabel: 'Confirmar devolución',
        requiredMessage: 'La observación es obligatoria.',
        width: 480,
        minLines: 3,
        maxLines: 5,
      ),
    );
    if (observation == null || observation.trim().isEmpty || !mounted) return;

    // El formulario secundario ya terminó su animación y liberó sus widgets.
    // Cerramos el detalle completamente antes de cambiar la declaración.
    final messenger = ScaffoldMessenger.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final navigator = Navigator.of(context);
    final detailRoute = ModalRoute.of(context);
    navigator.pop();
    if (detailRoute != null) await detailRoute.completed;

    try {
      await controller.returnForCorrection(declaration, observation.trim());
      AppMessage.showOnMessenger(
        messenger,
        'Declaración devuelta para corrección.',
        width: screenWidth >= 500 ? 380 : null,
      );
    } catch (error) {
      AppMessage.showOnMessenger(
        messenger,
        error.toString().replaceFirst('Exception: ', ''),
        isError: true,
        width: screenWidth >= 500 ? 380 : null,
      );
    }
  }

  /// Abre el formulario para editar un borrador propio.
  /// Carga los datos guardados para su modificación.
  /// Devuelve el borrador actualizado cuando la persona lo guarda.
  Future<void> _editDraft(Declaration declaration) async {
    final route = MaterialPageRoute<Declaration>(
      builder: (_) => DeclarationFormPage(
        initialDeclaration: declaration,
        initialUser: controller.user,
        repository: controller.repository,
        onSave: (draft) => controller.updateDraft(declaration, draft),
      ),
    );
    final draft = await Navigator.of(context).push<Declaration>(route);
    if (draft == null || !mounted) return;
    await route.completed;
    await _closeAfterFormSave('Datos actualizados.');
  }

  /// Abre el formulario para corregir una declaración devuelta.
  /// Utiliza los datos de la versión anterior como base.
  /// Permite guardar una nueva versión sin sustituir las firmas antiguas.
  Future<void> _newVersion(Declaration declaration) async {
    final route = MaterialPageRoute<Declaration>(
      builder: (_) => DeclarationFormPage(
        initialDeclaration: declaration,
        initialUser: controller.user,
        repository: controller.repository,
        onSave: (draft) => controller.createNewVersion(declaration, draft),
      ),
    );
    final draft = await Navigator.of(context).push<Declaration>(route);
    if (draft == null || !mounted) return;
    await route.completed;
    await _closeAfterFormSave('Nueva versión guardada.');
  }

  /// Cierra el detalle luego de que el formulario confirmó el guardado.
  /// Conserva el aviso de éxito en la pantalla principal.
  /// Evita cerrar el trámite cuando la persistencia falla.
  Future<void> _closeAfterFormSave(String message) async {
    final messenger = ScaffoldMessenger.of(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final detailRoute = ModalRoute.of(context);
    Navigator.of(context).pop();
    if (detailRoute != null) await detailRoute.completed;
    AppMessage.showOnMessenger(
      messenger,
      message,
      width: screenWidth >= 500 ? 380 : null,
    );
  }

  /// Gestiona la operación cancel.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<void> _cancel(Declaration declaration) async {
    final reason = await _showDialogAndWait<String>(
      (dialogContext) => const _TextInputPromptDialog(
        title: 'Anular trámite',
        fieldLabel: 'Motivo',
        hintText: 'Escriba el motivo de la anulación...',
        confirmLabel: 'Anular',
        requiredMessage: 'El motivo es obligatorio.',
        width: 450,
        minLines: 2,
        maxLines: 4,
      ),
    );
    if (reason == null || reason.trim().isEmpty || !mounted) return;
    await _runAfterClose(
      () => controller.cancelDeclaration(declaration, reason.trim()),
      successMessage: 'Declaración anulada.',
    );
  }

  /// Genera el PDF de la declaración seleccionada.
  /// Prepara los datos de la versión y las firmas registradas.
  /// Abre el documento para imprimirlo o guardarlo.
  Future<void> _generatePdf(Declaration declaration, {bool uploadFinal = false}) async {
    await _run(() async {
      final bytes = await _pdfService.generateBytes(declaration);
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'DeclaraHorario-v${declaration.version}-${declaration.id}.pdf',
      );
      if (uploadFinal && declaration.state == 'FINALIZADA') {
        final url = await controller.repository.uploadFinalPdf(declaration.id, bytes);
        await controller.recordPdfUpload(declaration, url);
        if (controller.isDemo && mounted) {
          AppMessage.show(context, 'PDF enviado al cuadro de impresión. Para guardarlo en la nube, configure Firebase.');
        } else if (mounted) {
          AppMessage.show(context, 'PDF final guardado en Cloud Storage.');
        }
      }
    });
  }

  /// Gestiona la operación run.
  /// Organiza los controles y los datos que requiere esta sección.
  /// Mantiene la presentación alineada con los valores y permisos actuales.
  Future<bool> _run(Future<void> Function() action) async {
    if (mounted) setState(() => _working = true);
    try {
      await action();
      if (mounted) {
        AppMessage.show(context, 'Acción registrada correctamente.');
      }
      return true;
    } catch (error) {
      if (mounted) {
        AppMessage.show(
          context,
          error.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }
}

/// Solicita un texto breve para una acción del trámite.
/// Muestra la indicación recibida y valida la respuesta cuando corresponde.
/// Devuelve el texto o informa que la operación fue cancelada.
class _TextInputPromptDialog extends StatefulWidget {
  /// Crea una instancia de _TextInputPromptDialog.
  /// Inicializa los datos necesarios para su funcionamiento.
  /// Permite utilizar el objeto desde el componente que lo necesita.
  const _TextInputPromptDialog({
    required this.title,
    required this.fieldLabel,
    required this.hintText,
    required this.confirmLabel,
    required this.requiredMessage,
    required this.width,
    required this.minLines,
    required this.maxLines,
  });

  final String title;
  final String fieldLabel;
  final String hintText;
  final String confirmLabel;
  final String requiredMessage;
  final double width;
  final int minLines;
  final int maxLines;

  /// Crea el objeto que administra el estado del componente.
  /// Asocia la pantalla con la clase que controla sus cambios.
  /// Devuelve la instancia de estado que utilizará Flutter.
  @override
  State<_TextInputPromptDialog> createState() => _TextInputPromptDialogState();
}

/// Controla el texto ingresado en el diálogo.
/// Gestiona la validación y las acciones de confirmación o cancelación.
/// Entrega el resultado al componente que abrió el diálogo.
class _TextInputPromptDialogState extends State<_TextInputPromptDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _textController;

  /// Inicializa el estado del componente al crearse.
  /// Prepara los controladores y las consultas que necesita la pantalla.
  /// Deja el widget listo para cargar y mostrar los datos.
  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
  }

  /// Libera los recursos utilizados por el componente.
  /// Cierra controladores y suscripciones que ya no se necesitan.
  /// Evita mantener recursos activos cuando se abandona la pantalla.
  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  /// Construye la interfaz visual del componente.
  /// Organiza los elementos, datos y acciones que corresponden a la pantalla.
  /// Devuelve los widgets que Flutter presenta a la persona usuaria.
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SizedBox(
          width: widget.width,
          child: Form(
            key: _formKey,
            child: TextFormField(
              controller: _textController,
              minLines: widget.minLines,
              maxLines: widget.maxLines,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.fieldLabel,
                hintText: widget.hintText,
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? widget.requiredMessage
                  : null,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (_formKey.currentState?.validate() ?? false) {
                Navigator.of(context).pop(_textController.text.trim());
              }
            },
            child: Text(widget.confirmLabel),
          ),
        ],
      );
}

