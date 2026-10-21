# Estado de integración y límites conocidos

## Integrado en esta entrega

- Tema visual compartido en `lib/core/app_theme.dart` aplicado desde `main.dart`.
- Menú de aulas disponible para el rol declarante/profesor con acceso de consulta.
- Reserva provisional al guardar borradores, comprobación de traslapes y coordinación con índice de disponibilidad y bloqueos.
- Reglas de Firestore para el índice de disponibilidad con versión de esquema.
- Restricción de retiro directo de horarios aprobados para el rol declarante; retiro administrativo con motivo e historial.
- Arquitectura original y flujo de declaraciones conservados.

## Pendiente antes de llamarlo terminado

1. **Fechas del período:** el período solo guarda nombre y `active`; faltan fechas de inicio/fin, selector de períodos históricos y validación integral de fechas contra el período seleccionado.
2. **Agenda por período:** las reservas existentes no tienen `periodId` uniforme. Falta migración de datos y filtrado de todas las consultas para que períodos distintos no se mezclen.
3. **Solicitud de retiro del profesor:** falta la colección/flujo de solicitudes, revisión del superior mientras el trámite está pendiente y autorización de RR. HH. después de finalizar. No se debe liberar una reserva aprobada sin esa autorización.
4. **`permission-denied`:** requiere verificar el documento `users/{uid}` y los permisos de la operación específica contra las reglas desplegadas. No se puede confirmar desde este entorno.
5. **Pruebas de ejecución:** no se pudo correr `flutter analyze`, `flutter test`, compilar Web ni probar reglas en Firebase Emulator/real.

No se deben presentar estos puntos como completados ni usar el proyecto con datos institucionales reales hasta resolverlos.
