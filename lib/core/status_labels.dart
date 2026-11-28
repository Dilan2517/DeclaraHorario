import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Traduce los estados internos a nombres claros para la interfaz.
/// Asigna un color y un icono coherentes con cada etapa del trámite.
/// Mantiene los códigos originales en los datos y las reglas del sistema.
class StatusLabels {
  /// Devuelve el nombre que debe ver la persona usuaria para cada estado.
  /// Sustituye los códigos técnicos por frases breves y fáciles de entender.
  /// Conserva un texto legible incluso cuando recibe un estado desconocido.
  static String forState(String state) => switch (state) {
        'INICIO' => 'Inicio',
        'PENDIENTE_ACEPTACION' => 'Pendiente de aceptación del profesor',
        'RECHAZADA_POR_DECLARANTE' => 'Rechazada por el profesor',
        'BORRADOR' => 'Borrador',
        'VALIDADA' => 'Horario validado',
        'PENDIENTE_FIRMA_DECLARANTE' => 'Pendiente de firma del profesor',
        'FIRMADA_POR_DECLARANTE' => 'Firmada por el profesor',
        'PENDIENTE_FIRMA_SUPERIOR' => 'En revisión del superior',
        'FIRMADA_POR_SUPERIOR' => 'Aprobada por el superior',
        'ENVIADA_A_RRHH' => 'Enviada a RR. HH.',
        'RECIBIDA_RRHH' => 'Recibida por RR. HH.',
        'FINALIZADA' => 'Trámite finalizado',
        'DEVUELTA' => 'Devuelta para corrección',
        'ANULADA' => 'Trámite anulado',
        'CICLO_CERRADO' => 'Ciclo cerrado',
        '' => 'Sin estado',
        _ => state.replaceAll('_', ' '),
      };

  /// Devuelve el color que identifica visualmente cada etapa del trámite.
  /// Usa tonos de la paleta institucional para mantener una apariencia consistente.
  /// Destaca los estados que requieren atención y diferencia los trámites finalizados.
  static Color colorForState(String state) => switch (state) {
        'PENDIENTE_ACEPTACION' => AppPalette.info,
        'RECHAZADA_POR_DECLARANTE' => AppPalette.danger,
        'BORRADOR' => AppPalette.warning,
        'VALIDADA' || 'PENDIENTE_FIRMA_DECLARANTE' => AppPalette.info,
        'FIRMADA_POR_DECLARANTE' => AppPalette.secondary,
        'PENDIENTE_FIRMA_SUPERIOR' => AppPalette.warning,
        'FIRMADA_POR_SUPERIOR' || 'ENVIADA_A_RRHH' => AppPalette.primary,
        'RECIBIDA_RRHH' => AppPalette.secondary,
        'FINALIZADA' => AppPalette.success,
        'DEVUELTA' => AppPalette.danger,
        'CICLO_CERRADO' => AppPalette.neutral,
        _ => AppPalette.neutral,
      };

  /// Selecciona un icono que ayuda a reconocer la etapa sin leer el código interno.
  /// Utiliza símbolos familiares para borradores, firmas, revisiones y cierres.
  /// Devuelve un icono neutral cuando el estado no está reconocido.
  static IconData iconForState(String state) => switch (state) {
        'INICIO' => Icons.flag_outlined,
        'PENDIENTE_ACEPTACION' => Icons.mark_email_unread_outlined,
        'RECHAZADA_POR_DECLARANTE' => Icons.cancel_outlined,
        'BORRADOR' => Icons.edit_note_outlined,
        'VALIDADA' => Icons.task_alt,
        'PENDIENTE_FIRMA_DECLARANTE' => Icons.draw_outlined,
        'FIRMADA_POR_DECLARANTE' => Icons.verified,
        'PENDIENTE_FIRMA_SUPERIOR' => Icons.rate_review_outlined,
        'FIRMADA_POR_SUPERIOR' => Icons.verified_user_outlined,
        'ENVIADA_A_RRHH' => Icons.send_outlined,
        'RECIBIDA_RRHH' => Icons.move_to_inbox,
        'FINALIZADA' => Icons.check_circle_outline,
        'DEVUELTA' => Icons.assignment_return_outlined,
        'ANULADA' => Icons.block,
        'CICLO_CERRADO' => Icons.lock_clock_outlined,
        _ => Icons.info_outline,
      };

  /// Explica brevemente lo que significa el estado seleccionado.
  /// El texto se utiliza como ayuda al pasar el cursor o consultar la etiqueta.
  /// Devuelve una explicación general para estados que no estén definidos.
  static String descriptionForState(String state) => switch (state) {
        'INICIO' => 'Punto inicial del historial de la declaración.',
        'PENDIENTE_ACEPTACION' => 'El profesor debe aceptar o rechazar los cursos, aulas y horarios asignados.',
        'RECHAZADA_POR_DECLARANTE' => 'El profesor rechazó la propuesta de declaración.',
        'BORRADOR' => 'La declaración está en preparación y todavía puede editarse.',
        'VALIDADA' => 'El horario superó las validaciones y está listo para firmarse.',
        'PENDIENTE_FIRMA_DECLARANTE' => 'La persona declarante debe confirmar la declaración bajo juramento.',
        'FIRMADA_POR_DECLARANTE' => 'El profesor firmó esta versión y puede enviarse al superior.',
        'PENDIENTE_FIRMA_SUPERIOR' => 'La declaración espera la revisión del superior asignado.',
        'FIRMADA_POR_SUPERIOR' => 'El superior aprobó y firmó la declaración.',
        'ENVIADA_A_RRHH' => 'La declaración fue enviada a Recursos Humanos.',
        'RECIBIDA_RRHH' => 'Recursos Humanos registró la recepción del trámite.',
        'FINALIZADA' => 'El trámite se cerró y queda disponible para consulta.',
        'DEVUELTA' => 'La declaración requiere correcciones indicadas por el superior.',
        'ANULADA' => 'El trámite fue anulado por una persona autorizada.',
        'CICLO_CERRADO' => 'El ciclo fue eliminado del catálogo. El trámite y sus documentos se conservan como historial.',
        _ => 'Estado actual de la declaración.',
      };
}

/// Presenta el estado como una etiqueta visual con color e icono.
/// Permite mostrar una versión compacta en tarjetas y una más amplia en detalles.
/// Explica el significado completo del estado mediante una ayuda emergente.
class DeclarationStatusChip extends StatelessWidget {
  /// Crea una etiqueta para el estado recibido.
  /// Permite elegir el tamaño adecuado para tarjetas, listas o detalles.
  /// Conserva el estado interno sin modificar los datos de la declaración.
  const DeclarationStatusChip({
    super.key,
    required this.state,
    this.compact = false,
  });

  final String state;
  final bool compact;

  /// Construye la etiqueta con el color, icono y texto del estado.
  /// Ajusta el espacio y el tamaño del texto según el formato seleccionado.
  /// Mantiene el texto accesible aunque la etiqueta se muestre de forma compacta.
  @override
  Widget build(BuildContext context) {
    final color = StatusLabels.colorForState(state);
    final label = StatusLabels.forState(state);
    return Tooltip(
      message: StatusLabels.descriptionForState(state),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 11,
          vertical: compact ? 5 : 7,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              StatusLabels.iconForState(state),
              color: color,
              size: compact ? 12 : 15,
            ),
            SizedBox(width: compact ? 5 : 7),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 175 : 280),
              child: Text(
                label,
                maxLines: compact ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: compact ? 10 : 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Presenta el paso del trámite de un estado al siguiente.
/// Utiliza etiquetas traducidas para evitar mostrar códigos internos en el historial.
/// Puede organizar los estados en una fila o en una columna compacta.
class DeclarationStatusTransition extends StatelessWidget {
  /// Crea una transición entre el estado anterior y el nuevo estado.
  /// Permite ajustar el tamaño y la orientación para cada pantalla.
  /// Usa "Inicio" cuando el evento no tiene un estado previo.
  const DeclarationStatusTransition({
    super.key,
    required this.previousState,
    required this.newState,
    this.compact = false,
    this.vertical = false,
  });

  final String previousState;
  final String newState;
  final bool compact;
  final bool vertical;

  /// Construye las dos etiquetas y el indicador de dirección.
  /// Presenta una flecha descendente en auditorías estrechas y horizontal en el detalle.
  /// Mantiene los nombres de estado legibles en ambas presentaciones.
  @override
  Widget build(BuildContext context) {
    final previous = DeclarationStatusChip(
      state: previousState.isEmpty ? 'INICIO' : previousState,
      compact: compact,
    );
    final next = DeclarationStatusChip(
      state: newState.isEmpty ? '' : newState,
      compact: compact,
    );
    if (vertical) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          previous,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Icon(
              Icons.arrow_downward_rounded,
              size: compact ? 12 : 16,
              color: AppPalette.muted,
            ),
          ),
          next,
        ],
      );
    }
    return Wrap(
      spacing: 7,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        previous,
        Icon(Icons.arrow_forward_rounded, size: 16, color: AppPalette.muted),
        next,
      ],
    );
  }
}
