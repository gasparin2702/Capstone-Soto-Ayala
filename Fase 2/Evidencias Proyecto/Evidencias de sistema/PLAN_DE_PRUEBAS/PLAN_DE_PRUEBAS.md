# Plan de pruebas de SITRAC-ANCI

> **Estado:** documento de planificación. No implica que las pruebas hayan sido ejecutadas; este plan se elaboró sin ejecutar suites ni comandos de prueba. Cuando se ejecute, registrar fecha, entorno, responsable y evidencia según la sección 7.

## 1. Objetivo y alcance

Validar que SITRAC-ANCI cumple el contrato funcional, normativo y de seguridad para el traspaso a UltraPort: ingesta INVGATE, trazabilidad y ciclo de vida con plazos de la Ley N° 21.663, autorización por transacciones, notificaciones Microsoft Graph App-Only/Teams y consola web.

**Incluye:** API .NET 10 (`net10.0`), SQL Server 2022 con Evolve `V0001`–`V0012`, Docker Compose, workers en segundo plano, frontend estático en el puerto `5500`.

**Excluye:** integración real con INVGATE y credenciales UltraPort (pendientes), envíos a la ANCI y canales adicionales.

## 2. Entorno de referencia

| Componente | Configuración de prueba |
| --- | --- |
| API | .NET 10, SDK fijado en `global.json` (`10.0.400`, `rollForward: latestFeature`). `http://127.0.0.1:5117`. |
| Docker Compose | Servicios `sqlserver` (2022, `DbSitrac`) y `sitrac-api`. `ASPNETCORE_ENVIRONMENT=Development` habilita Swagger; `Production` responde `404`. |
| Base de datos | Evolve `V0001`–`V0012` al arrancar la API; `IsEraseDisabled = true`; no editar migraciones aplicadas. |
| Webhook | `POST /api/Incidentes/invgate/webhook`, autenticación por header `X-Api-Key` (`WebhookApiKey`). |
| Identidad | JWT HMAC-SHA256, 9 policies `SITR_*`, claims `transaccion` por código. |
| Workers | Ciclo de vida 1 min, despachador Outbox 15 s, escalamiento SLA 1 min. |
| Notificaciones | Graph App-Only `POST /users/{RemitenteUpn}/sendMail`; Teams Incoming Webhook + Adaptive Cards (deshabilitado por defecto). |
| Frontend | Servidor estático en `http://127.0.0.1:5500`; `Sitrac.Frontend/js/api.js` usa `http://127.0.0.1:5117/api`. |
| Secretos de prueba | `.env` copiado de `.env.example`; marcadores `CAMBIAR_*` reemplazados solo en el entorno de prueba. Ningún secreto real versionado. |

**Datos de prueba recomendados:** usuario bootstrap con rol `Administrador SITRAC` (9 transacciones), analista (7), auditor (4), tickets `INV-PT-###` y fechas relativas al reloj del contenedor (usar UTC y margen de 2 minutos por el `PeriodicTimer`).

**Transacciones cubiertas:**

| Código | Endpoint protegido |
| --- | --- |
| `SITR_AUTE_INICIAR_SESION` | `POST /api/Auth/login` (claim emitida) |
| `SITR_AUTE_REGISTRAR_USUARIO` | `POST /api/Auth/register` |
| `SITR_INTE_INGESTAR_INCIDENTE` | Sembrada para integraciones |
| `SITR_INCI_CONSULTAR_INCIDENTES` | `GET /api/Incidentes` |
| `SITR_INCI_CONSULTAR_INCIDENTE` | `GET /api/Incidentes/{id}` |
| `SITR_INCI_CONSULTAR_HISTORIAL` | `GET /api/Incidentes/{id}/historial` |
| `SITR_INCI_CONFIRMAR_AVISO` | `POST /api/Incidentes/{id}/confirmar-aviso` |
| `SITR_INCI_REGISTRAR_INFORME` | `POST /api/Incidentes/{id}/informe` |
| `SITR_INCI_CERRAR_INCIDENTE` | `POST /api/Incidentes/{id}/cerrar` |

## 3. Tipos de prueba

| Tipo | Objetivo | Ejemplos en este plan |
| --- | --- | --- |
| **Unitarias** | Verificar reglas puras y servicios con dependencias simuladas, sin BD ni red. | `CalculadoraPrioridad` (fórmula `gravedad×3 + clasificación×2 + urgencia×40 + pesoHito×2`, umbrales 15/22/30, etiquetas); validación de DTO (`Comentario` 15–500, `Tipo` `P`/`F`, `NombreArchivo` ≤255); resolución de destinatarios y rechazo de marcadores en `ConfiguracionGraph`; transiciones válidas de `IncidenteServicio`. |
| **Integración** | Verificar API + SQL Server + Evolve + workers + Graph/Teams de extremo a extremo. | Arranque Docker, migraciones, bootstrap/login, webhook, ciclo manual y automático, Outbox, escalamiento, CORS y frontend. |
| **Rendimiento** | Medir latencia, throughput y estabilidad bajo carga representativa. | 50 incidentes/min durante 10 min por partición (por debajo del límite de 100/min), latencias p95, ausencia de deadlocks y retraso de workers. |
| **Seguridad** | Comprobar autenticación, autorización, aislamiento de secretos y manejo seguro de errores. | `401`/`403`, API key, JWT manipulado/expirado, 9 policies, rate limiting `429`, CORS, sin `ex.Message` en respuestas `500`, sin secretos versionados. |

## 4. Convenciones de resultado

- **PASS:** el resultado esperado y el código HTTP/estado coinciden exactamente.
- **FAIL:** desviación funcional, de estado en BD o de código HTTP sin impacto de seguridad.
- **BLOQUEO:** fallo que impide el despliegue (ver sección 6.3).
- **Estados de incidente:** `1` En triage, `2` Aviso enviado, `3` Preliminar enviado, `4` Cerrado.
- **Estados de hito:** `Pendiente`, `Cumplido`, `Cancelado` (`CodTipoHito`: 1 Aviso, 2 Preliminar, 3 Final).
- **Estados de `TbSitracNotificacionLog`:** `Pendiente`, `Enviada`, `Fallida`, `Cancelada`; canales `Email` y `Teams`.
- **Comportamiento conocido (no cambiar en este plan):** códigos de clasificación/gravedad inválidos terminan en `500` con mensaje genérico; no hay deduplicación por `codigoTicketInvgate`; Teams deshabilitado cancela filas pendientes; marcadores `CAMBIAR_*` impiden envíos Graph.

## 5. Casos de prueba

### 5.1 Arranque, migraciones y configuración

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-01 | Puertos `1433`, `5117`, `5500` libres; `.env` completo; sin volúmenes previos. | `docker compose config` → `docker compose up --build -d` → `docker compose ps` → `docker compose logs -f sitrac-api`. | Compose resuelve variables; `sitrac_sqlserver` `healthy`, `sitrac_api` `Up`; API crea `DbSitrac` y aplica `V0001`–`V0012`. | Contenedores `Up/healthy`; logs sin `Error al ejecutar las migraciones`. |
| CP-02 | Stack del CP-01 corriendo. | `docker compose restart sitrac-api` y revisar logs. | Evolve no reaplica ni borra esquema; arranque idempotente. | `Up`; 0 errores de migración. |
| CP-03 | BD migrada. | Consultar `TbSitracTransaccion`, `TbSitracPerfil`, `TbSitracRol` y `TbSitracPerfilTransaccion` con `AuditNotDeleted = 1`. | 9 transacciones, 5 perfiles, 4 roles; `Administrador SITRAC`=9, `Analista de Ciberseguridad`=7, `Auditor de Incidentes`=4, `Cuenta de Servicio INVGATE`=1; cada transacción pertenece a un solo perfil. | Filas activas; 0 duplicados. |
| CP-04 | BD migrada desde cero con V0012 aplicada. | `SELECT u.IdUsuario, u.NombreUsuario FROM TbSitracUsuario u LEFT JOIN TbSitracUsuarioRol ur ON ur.IdUsuario = u.IdUsuario AND ur.AuditNotDeleted = 1 WHERE u.IdUsuario = 1 AND u.NombreUsuario = 'admin';` | V0012 eliminó roles y usuario semilla inválido de V0007/V0011; no hay password factory (`Admin123!` no opera). | 0 filas; el bootstrap del CP-06 puede crear el administrador real. |
| CP-05 | `.env.example` copiado a `.env`. | Revisar todas las variables; `docker compose config`; consultar Swagger con `Development` y con `Production`. | Presentes SQL, `JwtSettings__*`, `WebhookApiKey`, `GraphConfig__*`, `TeamsConfig__*`, `FrontendSettings__*`, `Seguridad__HabilitarBootstrap`; sin secretos reales versionados; marcadores Graph rechazados. | `200` en `/swagger/index.html` con `Development`; `404` con `Production`. |

### 5.2 Autenticación, JWT y autorización

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-06 | `Seguridad__HabilitarBootstrap=true`; no existe `Administrador SITRAC`. | `POST /api/Auth/bootstrap` con `username`, `password`, `nombreCompleto`. | Usuario creado con hash PBKDF2 válido y asignado al rol `Administrador SITRAC` (9 transacciones). | `200` con `mensaje`. |
| CP-07 | CP-06 ejecutado. | Repetir bootstrap; luego cambiar `Seguridad__HabilitarBootstrap=false`, `docker compose up -d --force-recreate sitrac-api` y repetir. | Segunda llamada rechazada por existencia de un administrador real (no el seed); con flag `false`, rechazada por configuración. | `409`; luego `403`. |
| CP-08 | Usuario bootstrap creado. | `POST /api/Auth/login` con credenciales válidas; decodificar JWT. | Token HMAC-SHA256 con `nameid`, `unique_name`, `role`, `NombreCompleto`, `transacciones` y 9 claims `transaccion`; vigencia según `JwtSettings__ExpirationHours` (8 h por defecto). | `200` con `token`, `nombreCompleto`, `rol`. |
| CP-09 | API arrancada con V0012 aplicada. | Login con contraseña incorrecta; login con `admin` / `Admin123!` si el seed aún existiera en una BD migrada. | Respuesta genérica; no se emite token; V0012 debió eliminar el seed. | `401` con `Credenciales inválidas.` |
| CP-10 | Token de administrador vigente. | `POST /api/Auth/register` con `nombreRol` válido, con `nombreRol` inexistente/inactivo y sin `nombreRol`; hacer login con el usuario sin rol. | Válido devuelve `RolAsignado`; inválido rechazado; sin rol permite login pero sin transacciones hasta asignación SQL y nuevo login. | `200`; `400`; `200` + `403` en endpoint protegido. |
| CP-11 | Token válido obtenido. | Llamar `GET /api/Incidentes` sin header, con token modificado, expirado o con `issuer`/`audience` distinto. | Ninguna petición autentica. | `401` en todos los casos. |
| CP-12 | Tokens de administrador y auditor vigentes. | Auditor llama a `POST /api/Incidentes/{id}/confirmar-aviso`; administrador repite la acción sobre incidente en estado `1`. | Sin la transacción `SITR_INCI_CONFIRMAR_AVISO` el acceso es denegado; con ella se ejecuta la regla. | `403` (auditor); `200` o `400` según estado (administrador). |
| CP-13 | API arrancada con `Development`; misma IP/usuario. | Enviar 100 peticiones `GET /swagger/index.html` en 60 s y una adicional; esperar la siguiente ventana. | Límite fijo de 100/min por `unique_name` o IP, sin cola; la solicitud 101 se rechaza y luego se restaura. | `200` ×100; `429` ×1; `200` tras la ventana. |
| CP-14 | Frontend servido en `5500`. | Petición y preflight `OPTIONS` desde `http://127.0.0.1:5500` y desde otro origen; cabeceras personalizadas. | Solo orígenes de `FrontendSettings__AllowedOrigins` son aceptados; cualquier método/header permitido en el origen válido. | `200`/`204` en origen válido; sin `Access-Control-Allow-Origin` en origen inválido. |

### 5.3 Webhook INVGATE e ingesta

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-15 | `WebhookApiKey` configurada; catálogos sembrados. | `POST /api/Incidentes/invgate/webhook` con `X-Api-Key` válida y `{codigoTicketInvgate:"INV-PT-001", fechaTomaConocimiento:<ISO 8601>, codTipoClasificacionEmpresa:1, codTipoGravedad:4, descripcionSistemaAfectado:"Servidor web"}`. | Incidente creado en estado `1`; `CodTipoCanalEntrada=1`, `IndEsIncidenteReal=true`, `CodTipoDatosPersonales=3`; snapshot SLA Esencial `3 h / 72 h / 15 d`; hito 1 `Pendiente`. | `201` con `Mensaje` e `Id`. |
| CP-16 | API arrancada. | Repetir CP-15 sin `X-Api-Key`, con clave errónea y con `WebhookApiKey` vacío en configuración. | Ningún incidente creado; mensaje genérico de API key. | `401` en los tres casos. |
| CP-17 | API arrancada. | Enviar `codTipoClasificacionEmpresa=9` o `codTipoGravedad=9`. | Sin incidente válido; error genérico sin `ex.Message`. | `500` (comportamiento conocido en pruebas negativas). |
| CP-18 | CP-15 ejecutado. | Repetir el mismo `codigoTicketInvgate`. | Se crea otro incidente con `Id` distinto: no hay deduplicación. | `201`; 2 filas con el mismo ticket. |
| CP-19 | Graph/Teams según configuración de prueba. | Enviar gravedad `4`, Esencial u OIV, con `fechaTomaConocimiento ≈ ahora - 1 h` para elevar urgencia; y enviar gravedad `1` con fecha actual. | Caso crítico con score ≥30: correo inmediato y registro con `IdempotenciaKey=INC-{id}-HITO-{idHito}-CRITICO`. Caso no crítico: filas `Email` y `Teams` `Pendiente` programadas ≈ +30 s. | `201`; Estados `Enviada`/`Fallida` o `Pendiente` según corresponda. |
| CP-20 | Catálogos sembrados. | Webhook con `codTipoClasificacionEmpresa=2` (OIV). | Snapshot SLA `3 h` aviso, `24 h` preliminar, `15 d` final; clasificación `"OIV"` en notificaciones. | `201`; fila en `TbSitracIncidentePlazoSla` con esos plazos. |

### 5.4 Ciclo de vida manual y validaciones

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-21 | Incidente en estado `1`, hito 1 `Pendiente`, token con `SITR_INCI_CONFIRMAR_AVISO`. | `POST /api/Incidentes/{id}/confirmar-aviso` con `comentario` de 15–500 caracteres y `referenciaEnvio` ≤200. | Hito 1 `Cumplido`, hito 2 `Pendiente` con plazo preliminar, estado `2`, evento en historial, fila Teams encolada para el hito 2. | `200` con `Mensaje` e `IdIncidente`. |
| CP-22 | Incidente en estado `1`. | Comentario de 14 o 501 caracteres; `referenciaEnvio` de 201; incidente inexistente; incidente ya confirmado. | Validación de DTO, no encontrado y regla de estado respectivamente; sin cambios parciales. | `400`; `400`; `404`; `400`. |
| CP-23 | Incidente en estado `2`, hito 2 `Pendiente`. | `POST /api/Incidentes/{id}/informe` con `tipo:"P"`, `comentario` requerido, `nombreArchivo` ≤255 y `codTipoDatosPersonales` 1/2/3. | Fila en `TbSitracInformePreliminar`, `HayDatosPersonales` = `Sí`/`No`/`Desconocido`, hito 2 `Cumplido`, hito 3 `Pendiente`, estado `3`. | `200`. |
| CP-24 | Incidente en estado `2`. | `tipo:"X"`; `nombreArchivo` de 256 caracteres; incidente en estado distinto de `2`; id inexistente. | Sin informe creado; DTO/estado/existencia rechazados. | `400`; `400`; `400`; `404`. |
| CP-25 | Incidente en estado `3`, hito 3 `Pendiente`. | `POST /api/Incidentes/{id}/informe` con `tipo:"F"` y campos finales/OIV. | Fila en `TbSitracInformeCierre`, hito 3 `Cumplido`, estado permanece `3`. | `200`. |
| CP-26 | Incidente en estado `3`, hito 3 `Cumplido`. | `POST /api/Incidentes/{id}/cerrar` con `comentario` de 15–500 caracteres. | Estado `4`, historial con ámbito de cierre, hitos pendientes cancelados si los hubiera. | `200`. |
| CP-27 | Incidente creado. | Cerrar antes del informe final; cerrar con comentario corto; cerrar incidente ya cerrado; id inexistente. | Reglas de estado y validación rechazadas sin mutar el incidente. | `400`; `400`; `400`; `404`. |
| CP-28 | Token con transacciones de consulta. | `GET /api/Incidentes`, `GET /api/Incidentes/{id}` y `GET /api/Incidentes/{id}/historial`. | Lista, detalle e historial coherentes con las mutaciones de CP-21 a CP-26. | `200`; `404` si el id no existe. |

### 5.5 Workers en segundo plano y escalamiento SLA

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-29 | Incidente en estado `1` con `fechaTomaConocimiento ≈ ahora - 4 h`; worker activo. | Esperar hasta 2 minutos (frecuencia de 1 min). | Avance automático a estado `2`, hito 1 `Cumplido`, hito 2 `Pendiente`, evento con comentario de vencimiento de 3 h; notificaciones encoladas. | Estado `2`; 0 mutaciones parciales. |
| CP-30 | Incidente en estado `2`; Esencial con fecha `-73 h` u OIV con `-25 h`. | Esperar hasta 2 minutos. | Avance automático a estado `3`, hito 2 `Cumplido` y hito 3 `Pendiente`. | Estado `3`. |
| CP-31 | Incidente en estado `3` con fecha `-16 d` y hito 3 `Pendiente`. | Esperar hasta 2 minutos. | Cierre automático por vencimiento de 15 días: estado `4`, hito 3 `Cumplido`. Si el hito 3 no está pendiente, el worker no cierra. | Estado `4` o sin cambio según aplique. |
| CP-32 | Hito 1 `Pendiente` con vencimiento en ≈119 min (regla `120`), Graph/Teams configurados. | Esperar hasta 2 minutos; revisar envíos y columnas `UltimaReglaNotificada`, `ProximaNotificacionAt`, `ConteoNotificaciones`. | Se envía alerta de escalamiento y se reserva la notificación solo si el envío fue exitoso; se respetan `NotificarEmail`/`NotificarTeams` de la regla. | `ConteoNotificaciones` = 1; sin reserva si falló el envío. |
| CP-33 | CP-32 ejecutado con `RepetirCadaMinutos = NULL`. | Esperar un segundo ciclo del worker. | No se reenvía la misma regla mientras la reserva esté vigente. | `ConteoNotificaciones` sigue en 1; logs de reserva rechazada. |

### 5.6 Notificaciones: Outbox, Graph y Teams

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-34 | Incidente no crítico (score <30); despachador activo. | Crear ticket y revisar `TbSitracNotificacionLog` a los 0, 30 y 60 s. | Filas `Email`/`Teams` `Pendiente` con `FechaProgramada ≈ +30 s`; el despachador las procesa en su tick de 15 s; consolidación por canal. | `Enviada`, `Fallida` o `Cancelada` según configuración, en ≤45 s desde programación. |
| CP-35 | Credenciales Graph reales con permiso `Mail.Send` y buzón `RemitenteUpn` válido. | Crear ticket y revisar buzón emisor/destinatario y auditoría de correo. | `POST /users/{RemitenteUpn}/sendMail` exitoso; link generado con `FrontendSettings__BaseUrl` sin `/Sitrac.Frontend`. | Fila `Enviada` con `DestinatarioCorreo`, `ReferenciaTicket`, `IdMensajeProveedor` e `IdempotenciaKey`. |
| CP-36 | `GraphConfig__*` con marcadores `CAMBIAR_*` o credenciales incompletas. | Crear ticket y revisar logs/outbox. | `ConfiguracionGraph.EstaConfigurado()` devuelve `false`; no se llama a Graph; fallo controlado sin impedir el arranque ni la ingesta. | `Fallida`/`Pendiente` con mensaje en `MensajeError`; API `200`/`201` en sus endpoints. |
| CP-37 | `GraphConfig__DestinatarioCorreo` vacío; delegados activos en `TbSitracResponsable`. | Crear ticket y revisar destinatarios en el correo y en la auditoría. | Se resuelven los correos de `IndEsDelegadoCiberseguridad = 1` y `AuditNotDeleted = 1`; se ignoran inválidos y duplicados. | `Enviada` con destinatarios válidos; 0 envíos si no hay delegados. |
| CP-38 | Graph simulado con `429`/`503` o tiempo de espera. | Forzar fallo transitorio en un envío consolidado. | Reintentos hasta `GraphConfig__MaxReintentos + 1`, con `Retry-After`/backoff e intervalo `IntervaloEntreEnviosMs`; agotados los intentos, fila `Fallida`. | `Intentos` ≤ `MaxReintentos + 1`; `ProximoReintentoAt` informado; 0 duplicados tras éxito. |
| CP-39 | `TeamsConfig__Habilitado=false`; luego `true` con `WebhookUrl` y score ≥ `UmbralPrioridadMinima` (22); luego score <22. | Crear tickets con prioridades distintas y revisar outbox/webhook. | Deshabilitado: filas `Cancelada`. Habilitado y sobre umbral: Adaptive Card con ticket, prioridad y link. Bajo umbral: omitido con log. | `Cancelada`; `Enviada` o `Fallida` según respuesta del webhook; `Cancelada`/sin envío bajo umbral. |
| CP-40 | Índice único filtrado por `IdempotenciaKey` (V0010). | Insertar dos filas con la misma clave no nula. | Segunda inserción rechazada; no se producen dos correos para la misma clave. | Error de restricción en BD; 1 fila activa. |

### 5.7 Frontend y CORS

| ID | Precondición | Pasos / datos de entrada | Resultado esperado | HTTP / estado |
| --- | --- | --- | --- | --- |
| CP-41 | API arrancada; frontend servido con `npx serve Sitrac.Frontend -l 5500`. | Abrir `http://127.0.0.1:5500/login.html` e iniciar sesión con el usuario bootstrap. | Token en `localStorage.sitrac_token`, datos en `sitrac_user` y redirección a `index.html`. | `200` de `/api/Auth/login`; consola visible. |
| CP-42 | Usuario autenticado en la consola. | Listar incidentes, abrir detalle/historial y ejecutar acciones según rol. | Las acciones respetan las 9 transacciones; `401` redirige a login y `403` muestra falta de permiso. | `200` en consultas; `401`/`403` según token. |
| CP-43 | Frontend servido en `5500`; correos con link al incidente. | Servir desde otro puerto y revisar los links generados por las notificaciones. | Otro puerto produce error de red/CORS, no `401`; los links apuntan a `{BaseUrl}/index.html?idIncidente={id}`. | Sin `Access-Control-Allow-Origin` fuera de `5500`; link válido en correo/Teams. |

## 6. Criterios de aceptación / pase y fallo

### 6.1 Métricas y umbrales

| Ámbito | Métrica | Pase | Fallo / bloqueo |
| --- | --- | --- | --- |
| Funcionalidad | Casos CP-01 a CP-28 | 100% PASS | Cualquier FAIL en flujo crítico (ingesta, login, ciclo, cierre) |
| Migraciones | Scripts aplicados y rearranque | `V0001`–`V0012` sin errores; reinicio idempotente | Cualquier error de Evolve, pérdida de datos o modificación de migración aplicada |
| Contratos HTTP | Códigos esperados | 100% de coincidencia | `500` inesperado en caso positivo; `500` con `ex.Message` |
| Seguridad | Negativos de autenticación/autorización | 100% de `401`/`403` correctos | Cualquier bypass; secretos reales en repositorio o logs |
| Límite de solicitudes | Solicitud 101 en 60 s | `429`; restablecimiento tras la ventana | Permitir más de 100 o responder código distinto |
| SLA | Snapshot y avance de workers | `3 h / 72 h / 24 h / 15 d` exactos; avance en ≤2 min desde vencimiento | Desvío >1 min en snapshot o >2 min en worker; estado/hito incoherente |
| Transaccionalidad | Operaciones incidente + hito + historial | 0 estados parciales tras error simulado | Cualquier mutación parcial |
| Outbox | Tiempo desde `FechaProgramada` hasta procesamiento | ≤45 s (30 s de programación + tick de 15 s) | >45 s sostenido o filas `Pendiente` sin reintento |
| Reintentos | Intentos y backoff | ≤ `MaxReintentos + 1`; respeta `Retry-After` | Envíos duplicados tras éxito o violación del índice de idempotencia |
| Graph con marcadores | Llamadas a Graph | 0 llamadas mientras `CAMBIAR_*` esté presente | Cualquier intento de envío con credenciales de plantilla |
| Teams | Estado por defecto y umbral | `Cancelada` si deshabilitado; omitido bajo umbral 22 | Envío con Teams deshabilitado o sin `WebhookUrl` |
| Rendimiento | p95 en carga de 50 incidentes/min durante 10 min | Webhook ≤1000 ms; listado ≤500 ms; login ≤1000 ms; errores <1% | Superar umbrales o tasa de error ≥1% |
| Estabilidad | 30 min de operación | 0 excepciones no controladas; workers sin retraso >2 min | Cualquier excepción no controlada o deadlock |
| Arranque | `up --build` + migraciones | ≤120 s en entorno local | >120 s sin progreso o fallo de healthcheck |
| Cobertura futura | Si se crea suite automatizada | ≥70% en lógica crítica; 100% de endpoints con caso positivo/negativo | Cobertura inferior o endpoints sin caso negativo |

> Los umbrales de rendimiento corresponden al entorno local/Docker de referencia; deben reconfirmarse con UltraPort para producción.

### 6.2 Reglas de aprobación

- **APROBADO:** todos los casos críticos PASS, métricas dentro de umbral y 0 condiciones de bloqueo.
- **APROBADO CON OBSERVACIONES:** solo FAIL no críticos con consecuencia conocida (por ejemplo, `500` documentado para clasificación/gravedad inválida), registrados como mejora pendiente y sin impacto en el cumplimiento de plazos.
- **RECHAZADO:** cualquiera de las condiciones de bloqueo de la sección 6.3.

### 6.3 Condiciones de bloqueo

1. Fallo de arranque, de healthcheck o de migraciones Evolve.
2. Pérdida de datos, mutación parcial o violación de auditoría `AuditNotDeleted`.
3. Acceso no autorizado a endpoints protegidos o API key no validada.
4. Secreto real versionado, expuesto en logs o respuesta HTTP.
5. Respuestas `500` que devuelvan `ex.Message` o detalles internos.
6. Snapshot SLA erróneo o avance automático que incumpla los plazos de la Ley N° 21.663.
7. Envío duplicado de correo o violación del índice de idempotencia.
8. Intento de envío Graph con credenciales de plantilla o permiso `Mail.Send` ausente en entorno de producción.
9. Incumplimiento sostenido de los umbrales de rendimiento o estabilidad de la tabla 6.1.

### 6.4 Evidencia a archivar por ejecución

| Evidencia | Contenido |
| --- | --- |
| `docker compose ps` / `docker compose logs sitrac-api` | Estados de contenedores y ejecución de `V0001`–`V0012`. |
| Salidas `curl`/PowerShell | Código HTTP y cuerpo de cada caso, con secretos enmascarados. |
| Consultas SQL | Estados de incidente/hito, seed de seguridad, outbox e idempotencia. |
| Buzón Graph / webhook Teams | `IdMensajeProveedor`, destinatarios y respuesta del webhook. |
| Registro de ejecución | Fecha, entorno, responsable, versión/commit, resultados PASS/FAIL/BLOQUEO y observaciones. |

## 7. Notas de ejecución

- Este documento **no habilita ni ejecuta pruebas**: define la matriz de casos y criterios para ejecutarlos cuando exista la suite o el procedimiento manual.
- Antes de ejecutar, confirmar `.env` con marcadores reemplazados solo en el entorno de prueba; después de cada bloque, restaurar datos con `docker compose down -v && docker compose up --build -d` y repetir bootstrap.
- Registrar todo resultado en la plantilla de evidencia; no adjuntar secretos reales.
- Comportamiento conocido a documentar como observación, no como defecto nuevo: `500` para clasificación/gravedad inválidas, ausencia de deduplicación de tickets y Teams deshabilitado por defecto.

## 8. Referencias

- [`MANUAL.md`](MANUAL.md): instalación, configuración, verificación manual y troubleshooting.
- [`ARCHITECTURE.md`](ARCHITECTURE.md): capas, arranque, seguridad, endpoints y decisiones de diseño.
- [`README.md`](README.md): resumen general y ejecución local.
- [`AGENTS.md`](AGENTS.md): convenciones, secretos y reglas de modificación.
- `Sitrac.Servicio/Helpers/CalculadoraPrioridad.cs`, `Sitrac.Servicio/IncidenteServicio.cs`, `Sitrac.Servicio/NotificacionServicio.cs`, `Sitrac.Servicio/Seguridad/TransaccionesCatalogo.cs`.
- `Sitrac.MigracionBd/Scripts/V0004__PoblamientoCatalogosSitrac.sql`, `V0006__HitosYEscalamiento.sql`, `V0010__*.sql`, `V0011__*.sql`.
