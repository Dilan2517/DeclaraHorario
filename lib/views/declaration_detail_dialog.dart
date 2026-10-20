import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../widgets/app_message.dart';
import '../controllers/app_controller.dart';
import '../models/app_user.dart';
import '../models/declaration.dart';
import '../services/pdf_service.dart';
import 'declaration_form_page.dart';

/// Muestra datos, horarios, versiones, firmas y acciones permitidas por rol.
class DeclarationDetailDialog extends StatefulWidget {
  const DeclarationDetailDialog({
    super.key,
    required this.controller,
    required this.declaration,
  });

  final AppController controller;
  final Declaration declaration;

  @override
  State<DeclarationDetailDialog> createState() => _DeclarationDetailDialogState();
}

class _DeclarationDetailDialogState extends State<DeclarationDetailDialog> {
  AppController get controller => widget.controller;
  final PdfService _pdfService = PdfService();
  bool _working = false;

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
                    const Material(
                      color: Colors.white,
                      child: TabBar(
                        isScrollable: true,
                        labelColor: Color(0xFF176B68),
                        unselectedLabelColor: Color(0xFF71818B),
                        indicatorColor: Color(0xFF176B68),
                        tabs: [
                          Tab(icon: Icon(Icons.description_outlined, size: 18), text: 'Declaración'),
                          Tab(icon: Icon(Icons.timeline, size: 18), text: 'Seguimiento'),
                          Tab(icon: Icon(Icons.history, size: 18), text: 'Versiones y firmas'),
                        ],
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

  /// Espera a que el diálogo secundario termine su animación de cierre antes
  /// de continuar con acciones que modifican el estado o descartan otro diálogo.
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

  /// Cierra el detalle antes de ejecutar una acción que cambia el estado.
  /// Así el árbol de pestañas no se reconstruye durante la transición de rutas.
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
  Widget _header(Declaration declaration) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(22, 18, 18, 16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(color: const Color(0xFFE7F2F0), borderRadius: BorderRadius.circular(13)),
          child: const Icon(Icons.assignment_outlined, color: Color(0xFF176B68), size: 24),
        ),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(declaration.appointments.isEmpty ? 'Declaración jurada' : declaration.appointments.first.workplace,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF17394B))),
          const SizedBox(height: 4),
          Text('${declaration.ownerName} · Versión ${declaration.version} · ${declaration.unit}', style: const TextStyle(fontSize: 11, color: Color(0xFF70808A))),
          const SizedBox(height: 7),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _StatusBadge(state: declaration.state),
            Text('Responsable: ${declaration.currentResponsible}', style: const TextStyle(fontSize: 10, color: Color(0xFF70808A))),
          ]),
        ])),
        IconButton(tooltip: 'Cerrar', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
      ]),
    );
  }

  Declaration _currentDeclaration() {
    for (final item in controller.declarations) {
      if (item.id == widget.declaration.id) return item;
    }
    return widget.declaration;
  }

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
                          color: const Color(0xFFF8FAFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE0E7ED)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${entry.key + 1}. ${appointment.workplace}${appointment.isExternal ? ' · Otra institución' : ''}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1E4354))),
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
                style: const TextStyle(height: 1.5, color: Color(0xFF465D6B))),
          ),
          if (declaration.returnObservation.isNotEmpty) ...[
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Observación de devolución',
              icon: Icons.assignment_return_outlined,
              child: Text(declaration.returnObservation, style: const TextStyle(color: Color(0xFF9D5336), height: 1.45)),
            ),
          ],
        ],
      );

  Widget _timelineTab(Declaration declaration) {
    final events = declaration.events.reversed.toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Historial del trámite', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF193F51))),
        const SizedBox(height: 7),
        const Text('Los eventos se muestran del más reciente al más antiguo.', style: TextStyle(fontSize: 11, color: Color(0xFF71818B))),
        const SizedBox(height: 18),
        if (events.isEmpty) const Text('No hay actividad registrada.'),
        ...events.asMap().entries.map((entry) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 38,
            child: Column(children: [
              Container(width: 28, height: 28, decoration: const BoxDecoration(color: Color(0xFFE5F1EF), shape: BoxShape.circle), child: const Icon(Icons.check, color: Color(0xFF176B68), size: 16)),
              if (entry.key < events.length - 1) Container(width: 2, height: 56, color: const Color(0xFFDCE8E6)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE1E8EC))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entry.value.event, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF244758), fontSize: 13)),
                const SizedBox(height: 5),
                Text('${entry.value.userName} · ${_dateTimeLabel(entry.value.dateTime)} · Versión ${entry.value.version}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF71818B))),
                if (entry.value.previousState.isNotEmpty || entry.value.newState.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('${entry.value.previousState.isEmpty ? 'Inicio' : entry.value.previousState}  →  ${entry.value.newState}', style: const TextStyle(fontSize: 10.5, color: Color(0xFF176B68), fontWeight: FontWeight.w700)),
                ],
                if (entry.value.observation.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(entry.value.observation, style: const TextStyle(fontSize: 11.5, height: 1.4, color: Color(0xFF506672))),
                ],
              ]),
            ),
          ),
        ])),
      ],
    );
  }

  Widget _versionsTab(Declaration declaration) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _sectionCard(
            title: 'Versión activa',
            icon: Icons.description_outlined,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Versión ${declaration.version} · ${declaration.state}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF244758))),
              const SizedBox(height: 6),
              Text('Creada: ${_dateTimeLabel(declaration.createdAt)}', style: const TextStyle(fontSize: 11, color: Color(0xFF71818B))),
              Text('Última actualización: ${_dateTimeLabel(declaration.updatedAt)}', style: const TextStyle(fontSize: 11, color: Color(0xFF71818B))),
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
                      leading: const CircleAvatar(backgroundColor: Color(0xFFE9F2F0), child: Icon(Icons.lock_outline, color: Color(0xFF176B68), size: 19)),
                      title: Text('Versión $number · $state', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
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
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE5F2E9), child: Icon(Icons.verified_user_outlined, color: Color(0xFF3C815A), size: 18)),
                    title: Text(signature.kind == 'declarant' ? 'Profesor: ${signature.name}' : 'Superior jerárquico: ${signature.name}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    subtitle: Text('${_dateTimeLabel(signature.dateTime)} · Versión ${signature.version}\nID: ${signature.signatureId}\nSHA-256: ${signature.hash}', style: const TextStyle(fontSize: 10, height: 1.5)),
                  )).toList()),
          ),
          const SizedBox(height: 10),
          const Text('Nota: estas firmas son confirmaciones internas con usuario, fecha, versión e huella. No se presentan como firma digital certificada.', style: TextStyle(fontSize: 10.5, height: 1.45, color: Color(0xFF7B878E))),
        ],
      );

  Widget _sectionCard({required String title, required IconData icon, required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE0E7ED))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(icon, size: 19, color: const Color(0xFF176B68)), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF204656)))]),
          const SizedBox(height: 13),
          child,
        ]),
      );

  Widget _detailField(String label, String value) => SizedBox(
        width: 205,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Color(0xFF85929A), fontSize: 10)),
          const SizedBox(height: 3),
          Text(value.isEmpty ? 'No indicado' : value, style: const TextStyle(color: Color(0xFF304F5F), fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );

  String _dateTimeLabel(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? 'Sin fecha' : value;
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildActions(Declaration declaration, AppUser user) {
    final actions = <Widget>[];
    final isOwner = declaration.ownerUid == user.uid;
    if (isOwner && declaration.state == 'BORRADOR') {
      actions.add(_action(Icons.edit_note, 'Editar borrador', () => _editDraft(declaration)));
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
      actions.add(_action(Icons.draw, 'Aprobar y firmar', () => _confirmSupervisorSignature(declaration), primary: true));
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
    if (isOwner && declaration.state == 'DEVUELTA') {
      actions.add(_action(Icons.edit_document, 'Corregir / nueva versión', () => _newVersion(declaration), primary: true));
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

  Widget _action(IconData icon, String label, VoidCallback onPressed, {bool primary = false}) => primary
      ? FilledButton.icon(onPressed: _working ? null : onPressed, icon: Icon(icon, size: 17), label: Text(label))
      : OutlinedButton.icon(onPressed: _working ? null : onPressed, icon: Icon(icon, size: 17), label: Text(label));

  Future<void> _validate(Declaration declaration) async {
    setState(() => _working = true);
    try {
      final result = await controller.validateDeclaration(declaration);
      if (!mounted) return;
      await _showDialogAndWait<void>(
        (dialogContext) => AlertDialog(
          title: Row(children: [
            Icon(result.isValid ? Icons.check_circle_outline : Icons.error_outline, color: result.isValid ? const Color(0xFF34825E) : Colors.redAccent),
            const SizedBox(width: 9),
            Expanded(child: Text(result.isValid ? 'Validación completada' : 'Se encontraron errores')),
          ]),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total semanal declarado: ${result.totalWeeklyHours.toStringAsFixed(1)} horas.'),
              const SizedBox(height: 12),
              if (result.errors.isNotEmpty) ...[
                const Text('Errores que debe corregir', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                const SizedBox(height: 6),
                ...result.errors.map((message) => _bullet(message, const Color(0xFFB43A3A))),
              ],
              if (result.warnings.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text('Advertencias de jornada', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF976B11))),
                const SizedBox(height: 6),
                ...result.warnings.map((message) => _bullet(message, const Color(0xFF976B11))),
              ],
              if (result.isValid) ...[
                const SizedBox(height: 7),
                const Text('La declaración pasó las reglas bloqueantes. Puede continuar con la firma.', style: TextStyle(color: Color(0xFF357553))),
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

  Widget _bullet(String message, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: color)),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12.5, height: 1.4))),
        ]),
      );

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

  Future<void> _confirmSupervisorSignature(Declaration declaration) async {
    final accepted = await _showDialogAndWait<bool>(
      (dialogContext) => AlertDialog(
        title: const Text('Aprobar declaración'),
        content: const Text('Al confirmar, quedará registrada su firma interna asociada a esta versión y el trámite podrá enviarse a RR. HH.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Aprobar y firmar')),
        ],
      ),
    );
    if (accepted == true) {
      await _runAfterClose(
        () => controller.signAsSupervisor(declaration),
        successMessage: 'Declaración aprobada y firmada.',
      );
    }
  }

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

  Future<void> _editDraft(Declaration declaration) async {
    final route = MaterialPageRoute<Declaration>(
      builder: (_) => DeclarationFormPage(initialDeclaration: declaration, initialUser: controller.user, repository: controller.repository),
    );
    final draft = await Navigator.of(context).push<Declaration>(route);
    if (draft == null) return;
    await route.completed;
    if (!mounted) return;
    await _runAfterClose(
      () => controller.updateDraft(declaration, draft),
      successMessage: 'Datos actualizados.',
    );
  }

  Future<void> _newVersion(Declaration declaration) async {
    final route = MaterialPageRoute<Declaration>(
      builder: (_) => DeclarationFormPage(initialDeclaration: declaration, initialUser: controller.user, repository: controller.repository),
    );
    final draft = await Navigator.of(context).push<Declaration>(route);
    if (draft == null) return;
    await route.completed;
    if (!mounted) return;
    await _runAfterClose(
      () => controller.createNewVersion(declaration, draft),
      successMessage: 'Nueva versión guardada.',
    );
  }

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

class _TextInputPromptDialog extends StatefulWidget {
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

  @override
  State<_TextInputPromptDialog> createState() => _TextInputPromptDialogState();
}

class _TextInputPromptDialogState extends State<_TextInputPromptDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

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

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.state});
  final String state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'BORRADOR' => const Color(0xFF9A782B),
      'VALIDADA' || 'PENDIENTE_FIRMA_DECLARANTE' => const Color(0xFF3E7597),
      'FIRMADA_POR_DECLARANTE' || 'PENDIENTE_FIRMA_SUPERIOR' => const Color(0xFF4F6CA5),
      'DEVUELTA' => const Color(0xFFB55D47),
      'FIRMADA_POR_SUPERIOR' || 'ENVIADA_A_RRHH' || 'RECIBIDA_RRHH' => const Color(0xFF347D77),
      'FINALIZADA' => const Color(0xFF3C815A),
      _ => const Color(0xFF747F87),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Text(state.replaceAll('_', ' '), style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
    );
  }
}
