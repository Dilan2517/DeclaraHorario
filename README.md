# DeclaraHorario

Sistema web académico para la captura, validación, firma interna, revisión y seguimiento de declaraciones juradas de horario y jornada de trabajo. Proyecto basado en el documento **Proyecto Integrador 2: DeclaraHorario** de IF0009 - Desarrollo de Software IV, UCR Sede del Sur, II Ciclo 2026.

## Estado de la entrega

- Interfaz web Flutter con diseño adaptable.
- Arquitectura organizada en modelos, vistas, controlador y servicios.
- Modo demostración local listo para ejecutar, sin cuentas de Firebase.
- Modo Firebase con Authentication, Cloud Firestore y Cloud Storage, preparado para enlazar a un proyecto propio.
- Bloques por día, varios nombramientos y horarios de otras instituciones.
- Reglas de traslape, horas finales, intervalo excluido 12:00-13:00 y máximo de 10 horas al día.
- Flujo de borrador, validación, firma de declarante, firma del superior, devolución y nueva versión, recepción por RR. HH. y finalización.
- Historial de versiones, firmas internas con huella SHA-256, auditoría y generación de PDF.
- Administración de varios períodos académicos, cada uno con nombre, fechas y estado de recepción.
- Catálogo institucional de cursos: cada curso se registra con código, nombre y sede; el código es único dentro de cada sede y los cursos pueden desactivarse sin borrar su historial.
- Formulario de declaración con selector de ciclo; las fechas de vigencia se toman del período y no son editables por el profesor.
- Resumen del profesor con horario semanal personal y selector de período; las declaraciones quedan en el apartado Declaraciones.
- Agenda de aulas filtrada por período; una reserva de un ciclo no bloquea automáticamente el mismo horario de otro ciclo.
- Retiro de un bloque específico de una reserva, con motivo e historial, sujeto al rol autorizado.
- Reglas iniciales para Firestore y Cloud Storage, y pruebas de validación.

> **Importante:** el modo local funciona sin proyecto en la nube y guarda sus datos en el almacenamiento del navegador. Para utilizar autenticación y almacenamiento reales se deben crear y configurar recursos en una cuenta propia de Firebase. No se incluyen credenciales reales porque deben pertenecer al propietario del proyecto.

## Requisitos

- Flutter SDK con Dart 3.9 o superior.
- Visual Studio Code.
- Extensiones **Flutter** y **Dart** para Visual Studio Code.
- Google Chrome u otro navegador compatible con Flutter Web.

## Abrir y ejecutar en Visual Studio Code

1. Descomprima `DeclaraHorario_Proyecto_Completo.zip`.
2. En Visual Studio Code, seleccione **File > Open Folder** y abra la carpeta `DeclaraHorario`.
3. Abra la terminal integrada con **Terminal > New Terminal**.
4. Compruebe que Flutter está disponible:

   ```powershell
   flutter doctor
   ```

5. Descargue las dependencias:

   ```powershell
   flutter pub get
   ```

6. Ejecute la aplicación en el navegador:

   ```powershell
   flutter run -d chrome
   ```

La primera ejecución puede tardar más mientras Flutter descarga y compila las dependencias.

## Cuentas de demostración

El modo local no requiere registro. Seleccione un rol en la pantalla de inicio de sesión y utilice la contraseña `demo123`.

| Rol | Correo sugerido |
|---|---|
| Persona declarante | `declarante@ucr.ac.cr` |
| Superior jerárquico | `superior@ucr.ac.cr` |
| Administración / RR. HH. | `rrhh@ucr.ac.cr` |
| Administrador | `admin@ucr.ac.cr` |

En modo demostración, el rol se define en el selector de ingreso. El nombre de usuario se puede mantener como aparece en la tabla. La aplicación guarda los trámites en el navegador donde se ejecuta, así que cambiar a otro navegador o borrar sus datos puede hacer que no aparezcan.

## Recorrido recomendado para probarlo

1. Inicie sesión como **Persona declarante**.
2. Cree una declaración, complete los datos personales y registre uno o más nombramientos.
3. Agregue bloques de lunes a sábado. Puede marcar un nombramiento como horario de otra institución.
4. Guarde el borrador y abra el trámite.
5. Seleccione **Validar horario**. Corrija los traslapes, horas inválidas, bloques que invadan 12:00-13:00 o días que superen 10 horas.
6. Continúe a la firma, acepte explícitamente la declaración bajo juramento y envíe al superior.
7. Cierre sesión e ingrese como **Superior jerárquico**. Abra la bandeja de revisión y firme o devuelva con una observación obligatoria.
8. Si se devuelve, vuelva a entrar como declarante y cree una versión nueva. La versión devuelta se conserva en el historial.
9. Cuando el superior firma, envíe el trámite a RR. HH.
10. Ingrese como **Administración / RR. HH.**, registre la recepción y finalice el trámite.
11. Genere el PDF desde el detalle de la declaración. Con el estado `FINALIZADA`, RR. HH. o el administrador también pueden guardarlo en Cloud Storage cuando Firebase está configurado.
12. Para gestionar cursos, ingrese como **Administrador**, abra **Cursos**, registre el código y nombre y seleccione la sede a la que pertenece. El catálogo permite filtrar por sede y desactivar cursos sin eliminarlos.
13. Para probar los ciclos, ingrese como **Administrador**, abra **Administración** y use **Nuevo período** para crear cada ciclo con nombre y fechas, por ejemplo `I Ciclo 2026` y `II Ciclo 2026`. Active los períodos en los que se aceptarán nuevos borradores.
14. Como declarante, compruebe que el formulario permite elegir un período abierto y muestra sus fechas sin permitir editarlas. En Resumen cambie el período del horario personal.
15. En **Aulas**, seleccione el período en la agenda y compruebe que se muestran las reservas de ese ciclo. Pruebe retirar un solo bloque como administrador/superior/RR. HH. autorizado y compruebe el motivo en el historial.

## Estructura del proyecto

```text
DeclaraHorario/
├── lib/
│   ├── core/                 # Configuración general
│   ├── controllers/          # Estado y reglas del flujo
│   ├── models/               # Declaración, nombramientos, firmas y auditoría
│   ├── services/             # Autenticación, persistencia, validaciones y PDF
│   ├── views/                # Inicio de sesión, panel, formulario y detalle
│   ├── main.dart
│   └── firebase_options.dart # Marcador; reemplazar al configurar Firebase
├── test/                     # Pruebas de reglas de horario
├── web/                      # Entrada y manifiesto de Flutter Web
├── firestore.rules
├── storage.rules
├── firebase.json
├── MANUAL_USUARIO.md
└── CONFIGURACION_FIREBASE.md
```

## Ejecutar pruebas

```powershell
flutter test
```

Las pruebas cubren los casos válidos, traslapes entre bloques, descanso del mediodía, máximo diario y hora final inválida.

## Documentación adicional

- Manual de usuario editable: `MANUAL_USUARIO.md`.
- Manual listo para imprimir: `docs/Manual_Usuario_DeclaraHorario.pdf`.
- Alcance de las verificaciones realizadas y pendientes: `docs/ESTADO_VERIFICACION.md`.
- Lista de requisitos y control de cumplimiento: `docs/REQUISITOS_Y_CUMPLIMIENTO.md`.

## Configurar Firebase

Siga `CONFIGURACION_FIREBASE.md`. Para el modo real se utiliza:

```powershell
flutter run -d chrome --dart-define=USE_FIREBASE=true
```

Las cuentas reales deben crearse en Firebase Authentication y cada una debe tener un perfil en `users/{uid}` con el rol correspondiente. El administrador puede abrir el período desde la sección **Administración**.

## Construir la web para publicación

Con Firebase ya configurado y `USE_FIREBASE=true`:

```powershell
flutter build web --release --dart-define=USE_FIREBASE=true
firebase deploy --only hosting
```

Antes del despliegue, configure el ID del proyecto Firebase y publique las reglas de seguridad. Consulte la guía de configuración.

## Alcance académico y límites

- Las firmas son confirmaciones internas que registran usuario, fecha, versión, identificador y huella SHA-256. **No constituyen una firma digital certificada ni se presentan como equivalentes jurídicos de esta.**
- El modo demostración persiste en el navegador; no sincroniza automáticamente entre perfiles abiertos en distintos navegadores.
- Para mantener sencillo el prototipo, las versiones anteriores, firmas y eventos se almacenan como listas dentro del documento de la declaración. El modelo del enunciado también propone subcolecciones separadas; esa normalización puede ser una mejora posterior.
- Los perfiles y roles de Firebase se crean desde la consola administrativa. La aplicación no crea cuentas de Firebase Authentication desde el navegador.
- Las reglas incluidas son una base educativa que debe revisarse y probarse antes de usar datos reales institucionales.

## Correcciones incluidas en la revisión

- La validación rechaza cualquier bloque que se cruce con el intervalo excluido 12:00–13:00, incluido exactamente 12:00–13:00.
- Los traslapes muestran el intervalo exacto de conflicto y comparan las fechas de vigencia de los nombramientos.
- El máximo diario se calcula considerando los períodos de vigencia simultáneos, para no sumar ciclos que no coinciden.
- Se revalidan los horarios antes de registrar cualquiera de las firmas.
- La huella SHA-256 se calcula a partir de los datos estables de la versión, sin incluir estado ni fechas de actualización. Antes de la firma del superior se compara con la huella firmada por la persona declarante.
- La bandeja y la consulta del superior excluyen borradores y solo incluyen trámites en estados relacionados con su revisión.
- Las reglas de Firestore comprueban que las firmas tengan una huella SHA-256 con formato válido, que la firma del superior use la misma huella de la firma del declarante y que el historial de eventos solo crezca.
- La aplicación escucha actualizaciones de Firestore en tiempo real cuando Firebase está habilitado.
- El resumen cambia según el rol autenticado.
- La administración conserva varios períodos; cada declaración, solicitud e índice de disponibilidad incluyen el identificador del ciclo para separar horarios.
- El resumen del profesor muestra un horario semanal personal por período; las tarjetas y listas de trámites están en Declaraciones.
- El catálogo `courses` permite al administrador general registrar cursos asociados a una sede; la lectura del catálogo se limita a la sede del perfil para usuarios no administradores.
- Las agendas generales de aulas permiten cambiar de período, y el retiro de bloques actualiza la solicitud y su historial.
- La pestaña de seguimiento muestra los seis hitos principales del trámite además del historial de actuaciones.

## Verificación pendiente

El entorno usado para preparar esta revisión no tiene Flutter/Dart ni Firebase Emulator Suite instalados. Por eso no se puede afirmar que se hayan ejecutado la compilación, `flutter analyze`, `flutter test` ni las pruebas reales de reglas. Antes de entregar el proyecto, ejecuta `flutter pub get`, `flutter analyze` y `flutter test`, y prueba las reglas con Firebase Emulator Suite. Para la integración de períodos, publica el archivo `firestore.rules` actualizado y sigue `ACTUALIZACION_POR_PERIODOS.md`; después, como administrador, abre Aulas y espera a que termine la migración del índice a `schemaVersion: 4`. La conexión real a Firebase y el despliegue en Hosting siguen requiriendo la configuración de tu proyecto.

## Arquitectura y responsabilidades

Consulta [`docs/ARQUITECTURA_Y_RESPONSABILIDADES.md`](docs/ARQUITECTURA_Y_RESPONSABILIDADES.md) para ver qué responsabilidad tiene cada carpeta y qué verificaciones siguen pendientes. Las acciones del controlador están separadas por flujo; la separación completa del estado en objetos independientes aún está documentada como mejora pendiente.


## Asignaciones académicas y solicitudes especiales

El flujo académico se separa de la creación de declaraciones:

1. El administrador general registra cursos y les asigna una sede.
2. El superior jerárquico autenticado consulta profesores que tienen ese superior asignado en su perfil, además de cursos, aulas y ciclos de su propia sede. No selecciona la sede manualmente.
3. El superior crea una asignación de curso, aula, día y franja horaria. La asignación queda en `PENDING_ACCEPTANCE`.
4. El profesor consulta `Mis asignaciones` y acepta o rechaza cada asignación. El rechazo exige un motivo.
5. Cuando no quedan asignaciones pendientes y hay al menos una aceptada, el profesor puede generar una declaración para ese ciclo. La declaración creada continúa por el flujo existente de validación, firmas del profesor y superior, RR. HH. y cierre.
6. El profesor puede enviar solicitudes especiales de aula independientes de sus cursos. El superior de la sede las aprueba o rechaza.
7. La agenda de cada aula incorpora asignaciones académicas y solicitudes especiales, además de las reservas y bloqueos existentes.

### Nuevas colecciones de Firestore

- `teachingAssignments`: asignaciones creadas por superiores y decisiones de aceptación/rechazo del profesor.
- `specialClassroomRequests`: solicitudes de aula para actividades no asociadas a cursos regulares.
- `campusDirectory`: directorio mínimo de usuarios de cada sede para seleccionar profesores sin dar acceso a identificación, teléfono u otros datos privados de `users`. El administrador lo sincroniza al iniciar sesión.

Los perfiles de profesor, superior y RR. HH. deben tener `campusId` configurado en `users/{uid}`. El administrador general no requiere sede. Los cursos deben tener `campusId`; las consultas de cursos, aulas y profesores se limitan automáticamente a la sede del perfil.

### Publicar reglas

Después de integrar esta versión, publicar las reglas actualizadas: `firebase deploy --only firestore:rules`. Las reglas nuevas restringen la creación de asignaciones al superior de la sede y las decisiones al profesor propietario; las solicitudes especiales solo las puede resolver el superior de esa sede.

### Nota de disponibilidad

La aplicación valida solapamientos al crear asignaciones y solicitudes, incluyendo reservas heredadas y bloqueos administrativos. Para concurrencia real entre múltiples usuarios, conviene migrar la reserva de franjas a una transacción/Cloud Function centralizada antes de desplegar a producción.
