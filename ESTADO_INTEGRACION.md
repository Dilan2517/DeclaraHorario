# Estado de integración y límites conocidos

## Integrado en esta entrega

- Catálogo de cursos por sede en la sección **Cursos** del administrador general. Cada curso tiene código, nombre, sede y estado; la validación de duplicados se realiza por sede. Se agregó persistencia local/Firebase y reglas de Firestore.

- Tema visual compartido en `lib/core/app_theme.dart` aplicado desde `main.dart`.
- Menú de aulas disponible para el rol declarante/profesor con acceso de consulta.
- Reserva provisional al guardar borradores, comprobación de traslapes y coordinación con índice de disponibilidad y bloqueos.
- Reglas de Firestore para el índice de disponibilidad con versión de esquema.
- Restricción de retiro directo de horarios aprobados para el rol declarante; retiro administrativo con motivo e historial.
- Arquitectura original y flujo de declaraciones conservados.

## Pendiente antes de llamarlo terminado

- **Asignación académica:** todavía falta implementar el flujo completo para que el superior asigne cursos, aulas y horarios, el profesor acepte o rechace, y la agenda central se alimente de esas asignaciones. El catálogo de cursos ya está preparado para ese módulo.

1. **Fechas del período:** el período solo guarda nombre y `active`; faltan fechas de inicio/fin, selector de períodos históricos y validación integral de fechas contra el período seleccionado.
2. **Agenda por período:** las reservas existentes no tienen `periodId` uniforme. Falta migración de datos y filtrado de todas las consultas para que períodos distintos no se mezclen.
3. **Solicitud de retiro del profesor:** falta la colección/flujo de solicitudes, revisión del superior mientras el trámite está pendiente y autorización de RR. HH. después de finalizar. No se debe liberar una reserva aprobada sin esa autorización.
4. **`permission-denied`:** requiere verificar el documento `users/{uid}` y los permisos de la operación específica contra las reglas desplegadas. No se puede confirmar desde este entorno.
5. **Pruebas de ejecución:** no se pudo correr `flutter analyze`, `flutter test`, compilar Web ni probar reglas en Firebase Emulator/real.

No se deben presentar estos puntos como completados ni usar el proyecto con datos institucionales reales hasta resolverlos.


## Actualización de flujo académico (26-11-2026)

- Se incorporó la colección `teachingAssignments` para asignar curso, aula, ciclo, día y horario a un profesor de la misma sede.
- Se incorporó aceptación/rechazo del profesor, con motivo obligatorio para rechazar.
- Se agregó generación de declaración a partir de las asignaciones aceptadas del ciclo; la declaración continúa por el flujo previo de firmas y RR. HH.
- Se incorporó `specialClassroomRequests` para actividades especiales de profesores, con aprobación/rechazo del superior de la sede.
- La agenda de aulas ahora integra asignaciones y solicitudes especiales con reservas existentes.
- Se actualizaron las reglas de Firestore para acceso por sede y permisos de cada transición.
- Se agregó `campusDirectory`, un directorio mínimo sincronizado por el administrador para que los superiores seleccionen profesores sin leer datos personales privados.
- Pendiente de ejecución en entorno Flutter: `dart format`, `flutter analyze`, `flutter test` y pruebas de integración con Firestore Emulator/proyecto de pruebas.
- Pendiente para producción: garantizar atomicidad de la reserva de intervalos con transacciones/Cloud Functions y verificar reglas con usuarios de cada rol.
