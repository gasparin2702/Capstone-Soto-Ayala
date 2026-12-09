# Registro Descriptivo de Evidencias — SITRAC-ANCI

Este documento detalla el contenido de cada captura de pantalla entregada como evidencia para la ejecución del Plan de Pruebas, indicando el caso evaluado, la acción realizada y el resultado observado.

## 5.1 Arranque, migraciones y configuración

| Caso (CP) | ¿Qué se probó? | ¿Qué muestra el resultado (Evidencia)? |
| :--- | :--- | :--- |
| **CP-01** | Arranque con Docker Compose y migraciones. | Salida de `docker compose` mostrando `sitrac_api` en Running y `sitrac_sqlserver` en Healthy. Logs de Evolve confirmando la aplicación de migraciones desde `V0001` a `V0012` (`Database migrated to version 0012`). |
| **CP-02** | Reinicio idempotente de la API. | Logs de `sitrac-api` tras reinicio. Se observa que Evolve se inicializa y reporta `Database is up to date. No migration needed`, seguido de `Application started`. |
| **CP-03** | Catálogos de seguridad en SQL. | Consulta SQL que arroja exactamente `9` Transacciones, `5` Perfiles y `4` Roles. Desglose de transacciones por rol (Administrador: 9, Analista: 7, etc.). |
| **CP-04** | Limpieza del usuario semilla por V0012. | Consulta SQL a la tabla de usuarios buscando el `IdUsuario = 1`. El resultado es `(0 rows affected)`, confirmando que el seed `admin` fue eliminado correctamente. |
| **CP-05** | Variables de entorno y Swagger. | Variables en consola (`Development`, `HabilitarBootstrap: true`). Petición a `/swagger/index.html` devolviendo `StatusCode: 200 OK`. |

## 5.2 Autenticación, JWT y autorización

| Caso (CP) | ¿Qué se probó? | ¿Qué muestra el resultado (Evidencia)? |
| :--- | :--- | :--- |
| **CP-06** | Bootstrap inicial. | POST a `/api/Auth/bootstrap` con las credenciales iniciales. La consola devuelve el mensaje `Administrador inicial creado.` |
| **CP-07a** | Repetición de Bootstrap. | POST a `/api/Auth/bootstrap` intentando crear un segundo administrador. El script captura el error `Bootstrap duplicado -> HTTP 409`. |
| **CP-07b** | Bootstrap deshabilitado. | POST a `/api/Auth/bootstrap` (con variable de entorno en false). El script captura el error `Bootstrap deshabilitado -> HTTP 403`. |
| **CP-08** | Login y claims JWT. | Decodificación del payload de un token válido. Se observan los datos del usuario, `nbf`, `exp`, y el arreglo de los 9 claims `SITR_*` correspondientes. |
| **CP-09** | Credenciales inválidas. | Petición de login con contraseña incorrecta. El bloque catch muestra `Login invalido -> HTTP 401`. |
| **CP-10** | Registro con rol válido, inválido y sin rol. | (3 capturas) 1. Registro con rol válido: `200 OK` (RolAsignado). 2. Rol inexistente: `HTTP 400`. 3. Sin rol: `200 OK` (login permitido) pero consulta posterior da `HTTP 403`. |
| **CP-11** | Acceso sin token / token alterado. | Dos peticiones a `/api/Incidentes`. Sin cabecera devuelve `Sin token -> HTTP 401`. Con token manipulado devuelve `Token alterado -> HTTP 401`. |
| **CP-12** | Autorización por transacción. | Usuario con rol "Auditor" intenta hacer un POST a `/confirmar-aviso`. El sistema deniega el acceso mostrando `Auditor confirmar-aviso -> HTTP 403`. |
| **CP-13** | Rate limiting (100 req/min). | Envío masivo de peticiones. El agrupamiento muestra `200 (Count: 100)` y `429 (Count: 5)`. El detalle confirma que la petición 100 fue exitosa y de la 101 en adelante se bloquea con `429`. |
| **CP-14** | CORS permitido y rechazado. | Petición preflight (`OPTIONS`) desde `http://127.0.0.1:5500` devuelve headers `Access-Control-Allow-Origin`. Desde `:9999` no devuelve headers CORS. |

## 5.3 Webhook INVGATE e ingesta

| Caso (CP) | ¿Qué se probó? | ¿Qué muestra el resultado (Evidencia)? |
| :--- | :--- | :--- |
| **CP-15** | Ingesta INVGATE válida. | POST al webhook con API Key válida y payload correcto. Devuelve `Incidente registrado exitosamente` con `id: 1`. |
| **CP-16** | Webhook sin API Key. | POST al webhook omitiendo la cabecera `X-Api-Key`. El bloque catch muestra `Sin API key -> HTTP 401`. |
| **CP-17** | Clasificación/gravedad inválida. | POST al webhook con `codTipoClasificacionEmpresa: 9` y `codTipoGravedad: 9`. Devuelve `Catalogo invalido -> HTTP 500` (Comportamiento conocido). |
| **CP-18** | Ticket repetido (Sin deduplicación). | POST al webhook con el mismo ticket (`INV-PT-001`). Se registra exitosamente un nuevo incidente con `id: 2`, demostrando la falta de validación de duplicados. |
| **CP-20** | Ingesta OIV. | POST al webhook con `codTipoClasificacionEmpresa: 2` (OIV). Devuelve `Incidente registrado exitosamente` con `id: 5`. |

## 5.4 Ciclo de vida manual y validaciones

| Caso (CP) | ¿Qué se probó? | ¿Qué muestra el resultado (Evidencia)? |
| :--- | :--- | :--- |
| **CP-21** | Confirmar aviso. | POST a `/confirmar-aviso` con comentario válido. Devuelve `Aviso confirmado.` e `idIncidente: 9`. |
| **CP-22** | Validación negativa en aviso. | POST a `/confirmar-aviso` con un comentario de 14 caracteres. El script captura `Comentario corto aviso -> HTTP 400`. |
| **CP-23** | Registrar informe preliminar. | POST a `/informe` con `tipo: "P"`, nombre de archivo y datos válidos. Devuelve `Informe registrado.` e `idIncidente: 9`. |
| **CP-24** | Validación negativa en informe. | POST a `/informe` con `tipo: "X"`. El script captura `CP-24 (tipo X) -> HTTP 400`. |
| **CP-25** | Registrar informe final (FALLO). | POST a `/informe` con `tipo: "F"`. El sistema devuelve un error interno: `CP-25 (informe F) -> HTTP 500 (registrar como FAIL en evidencia)`. |
| **CP-26** | Cierre de incidente (BLOQUEADO). | Script condicional en PowerShell. Al haber fallado el CP-25 (informe final), se bloquea el cierre y muestra `CP-26 omitido/bloqueado porque CP-25 (informe F) devolvió 500`. |
| **CP-27** | Validación negativa en cierre. | POST a `/cerrar` con un comentario muy corto. El script captura `CP-27 (cierre corto) -> HTTP 400`. |
| **CP-28** | Consulta de detalle, historial e ID inválido. | Tres capturas: 1 y 2. Consultas exitosas a `/api/Incidentes/{id}` y `/historial` (devuelven JSON completo). 3. Consulta a ID `999999` devuelve `CP-28 (ID inexistente) -> HTTP 404`. |

## 5.6 Notificaciones (Outbox, Graph y Teams) y 5.7 Frontend

| Caso (CP) | ¿Qué se probó? | ¿Qué muestra el resultado (Evidencia)? |
| :--- | :--- | :--- |
| **CP-34 / CP-39** | Outbox y Teams deshabilitado. | Consulta SQL a `TbSitracNotificacionLog`. Muestra registros de Email en estado `Fallida` (intentos 3) y registros de Teams en estado `Cancelada` (intentos 0). |
| **CP-36** | Rechazo de Graph sin credenciales. | Consulta SQL a la columna `MensajeError`. Muestra: `Microsoft Graph no configurado (faltan credenciales o remitente)`. El sistema no intenta enviar. |
| **CP-39** | Log de Teams deshabilitado. | Consulta SQL a la columna `MensajeError` para el canal Teams. Muestra: `Teams deshabilitado o sin WebhookUrl configurado`. |
| **CP-40** | Índice único de idempotencia. | Ejecución de un `INSERT` manual en SQL Server con una `IdempotenciaKey` duplicada. El motor devuelve `Msg 2601... Cannot insert duplicate key row... with unique index 'UX_TbSitracNotificacionLog_IdempotenciaKey'`. |
| **CP-41** | Login en consola web (`login.html` -> `index.html`). | Tras iniciar sesión en `http://127.0.0.1:5500/login.html`, el navegador redirige a `index.html` con la sesión activa (`Administrador Inicial`) y carga los 7 incidentes registrados en "Mi cola". |
| **CP-42** | Frontend (Consola e Historial). | (2 capturas) 1. Pantalla principal "Mi cola" con la lista de incidentes, prioridades y plazos. 2. Pantalla de "Detalle del caso" con la barra de tiempo, historial y acciones disponibles. |
| **CP-43** | CORS fuera de `5500` y enlace en correo (omitida). | Prueba diferida/omitida: CORS ya cubierto en `CP-14`; la verificación del enlace `{BaseUrl}/index.html?idIncidente=` en correo real se omitió por falta de credenciales reales de Microsoft Graph. Sin captura asociada. |

---
### Observaciones Críticas para el Informe Final
1.  **Fallo en CP-25:** El endpoint de informe final (`tipo: "F"`) está arrojando un error `HTTP 500`. Se debe revisar el log del contenedor `sitrac_api` para diagnosticar (posiblemente un error en el DTO `codTipoInformeCierre` o en la consulta SQL).
2.  **Bloqueo en CP-26:** Consecuencia directa del fallo del CP-25. El script detuvo correctamente la prueba para no forzar un estado inconsistente.