# Arquitectura de SITRAC-ANCI

## 1. Propósito

SITRAC-ANCI es una API REST y una consola web estática para la trazabilidad y notificación automática de incidentes de ciberseguridad reportados a la ANCI bajo la Ley N° 21.663.

La solución:

- recibe incidentes desde INVGATE mediante un webhook protegido con API key;
- persiste incidentes, hitos, plazos SLA, informes, historial y notificaciones;
- calcula prioridad y avanza el ciclo de vida mediante servicios en segundo plano;
- notifica por correo mediante Microsoft Graph App-Only y, opcionalmente, Microsoft Teams;
- controla el acceso mediante JWT con autorización por transacciones.

## 2. Contexto del sistema

```mermaid
flowchart LR
    INVGATE[INVGATE] -->|POST /api/Incidentes/invgate/webhook<br/>X-Api-Key| API[Sitrac.Servidor]
    FRONT[Sitrac.Frontend<br/>login.html / index.html] -->|REST + Bearer JWT| API
    API --> SERV[Sitrac.Servicio]
    WORKERS[BackgroundServices<br/>ciclo de vida / outbox / escalamiento] --> SERV
    SERV --> REPO[Sitrac.Repositorio]
    REPO --> DA[Sitrac.AccesoDatos]
    DA --> DB[(SQL Server<br/>DbSitrac)]
    MIG[Sitrac.MigracionBd<br/>Evolve V0001-V0012] -->|al iniciar la API| DB
    SERV -->|Microsoft Graph sendMail| GRAPH[Microsoft 365 / Exchange Online]
    SERV -->|Incoming Webhook| TEAMS[Microsoft Teams]
```

## 3. Stack tecnológico

| Capa | Tecnología |
|---|---|
| Lenguaje | C# con .NET 10 (`net10.0`), SDK fijado en `global.json` |
| API | ASP.NET Core Web API, controladores, JWT Bearer, rate limiting, CORS, Swagger en Development |
| Negocio | Servicios de dominio, options pattern, `BackgroundService` + `PeriodicTimer` |
| Persistencia | Dapper + `Microsoft.Data.SqlClient`, SQL parametrizado y transacciones |
| Base de datos | SQL Server 2022 |
| Migraciones | Evolve 3.2.0 con scripts `V0001`–`V0012` |
| Notificaciones | Microsoft Graph 6.10.0 con Azure.Identity 1.21.0 (App-Only `sendMail`) e Incoming Webhook de Teams con Adaptive Cards |
| Frontend | HTML, CSS y módulos ES nativos de JavaScript, sin bundler |
| Infraestructura local | Docker Compose con SQL Server y API |

## 4. Proyectos y dependencias

| Proyecto | Responsabilidad | Referencias |
|---|---|---|
| `Sitrac.Servidor` | Composición de la aplicación, controladores, autenticación, autorización, CORS, rate limiting, Swagger y ejecución de migraciones | `Sitrac.Servicio`, `Sitrac.Repositorio`, Evolve, JwtBearer, Swashbuckle |
| `Sitrac.Servicio` | Casos de uso, cálculo de prioridad, ciclo de vida, notificaciones, seguridad y workers | `Sitrac.Repositorio`, Microsoft.Graph, Azure.Identity, Jwt, hosting y options |
| `Sitrac.Repositorio` | Modelos y repositorios Dapper | `Sitrac.AccesoDatos`, Dapper |
| `Sitrac.AccesoDatos` | Fábrica de conexiones SQL Server | `Microsoft.Data.SqlClient`, configuración |
| `Sitrac.MigracionBd` | Scripts SQL versionados ejecutados por Evolve | Sin dependencias de proyecto internas |
| `Sitrac.Frontend` | Consola web estática: login, cola, detalle, acciones y guía | Ninguna; consume la API por HTTP |

Las dependencias entre proyectos son siempre hacia capas inferiores:

```
Sitrac.Servidor -> Sitrac.Servicio -> Sitrac.Repositorio -> Sitrac.AccesoDatos
       └───────────────────────────────────────────────────┘
```

`Sitrac.Servidor` referencia directamente `Sitrac.Repositorio` además de `Sitrac.Servicio`; no existe referencia inversa.

`Sitrac.MigracionBd` no es referenciado en tiempo de compilación por la API: sus scripts se copian y ejecutan al arranque.

## 5. Arranque y composición

`Sitrac.Servidor/Program.cs` realiza, en orden:

1. Carga de configuración desde `appsettings.json`, `appsettings.{Environment}.json`, variables de entorno y, en Development, user-secrets.
2. Registro de options: `ConfiguracionGraph`, `ConfiguracionTeams`, `ConfiguracionFrontend`, `ConfiguracionJwt` y `ConfiguracionSeguridad`.
3. Registro DI:
   - `IFabricaConexionBd` como singleton.
   - Repositorios y servicios como scoped.
   - `IAutenticacionServicio`, `ISeguridadServicio`, `ISeguridadRepositorio`.
   - Hosted services: `AvanzadorCicloVidaServicio`, `DespachadorNotificacionServicio`, `EscalamientoSlaServicio`.
4. Configuración JWT Bearer con validación de firma, issuer, audience y expiración.
5. Registro de policies de autorización desde `TransaccionesCatalogo.Todas`.
6. Rate limiter global de 100 peticiones por minuto por usuario o IP.
7. Registro de controladores, endpoints API Explorer y Swagger.
8. CORS con orígenes de `FrontendSettings:AllowedOrigins` y fallback local cuando el arreglo está vacío.
9. Middleware: `UseCors`, `UseRateLimiter`, `UseAuthentication`, `UseAuthorization`.
10. Ejecución de migraciones Evolve.
11. Swagger en Development, `UseHttpsRedirection`, `MapControllers` y `app.Run()`.

La función `EjecutarMigracionesEvolve`:

- obtiene `ConnectionStrings:SitracConnection`;
- crea la base `DbSitrac` desde `master` si no existe;
- aplica los scripts desde `../Sitrac.MigracionBd/Scripts`;
- usa `IsEraseDisabled = true`, por lo que nunca borra la base.

## 6. Modelo de seguridad

### 6.1 Catálogo de transacciones

`Sitrac.Servicio/Seguridad/TransaccionesCatalogo.cs` define 9 códigos con prefijo `SITR`:

| Código | Módulo | Uso principal |
|---|---|---|
| `SITR_AUTE_INICIAR_SESION` | AUTE | Claim emitida en el login |
| `SITR_AUTE_REGISTRAR_USUARIO` | AUTE | Policy de `/api/Auth/register` |
| `SITR_INTE_INGESTAR_INCIDENTE` | INTE | Transacción sembrada para integraciones |
| `SITR_INCI_CONSULTAR_INCIDENTES` | INCI | `GET /api/Incidentes` |
| `SITR_INCI_CONSULTAR_INCIDENTE` | INCI | `GET /api/Incidentes/{id}` |
| `SITR_INCI_CONSULTAR_HISTORIAL` | INCI | `GET /api/Incidentes/{id}/historial` |
| `SITR_INCI_CONFIRMAR_AVISO` | INCI | `POST /api/Incidentes/{id}/confirmar-aviso` |
| `SITR_INCI_REGISTRAR_INFORME` | INCI | `POST /api/Incidentes/{id}/informe` |
| `SITR_INCI_CERRAR_INCIDENTE` | INCI | `POST /api/Incidentes/{id}/cerrar` |

El prefijo se mantiene en tres puntos: `ConfiguracionSeguridad.PrefijoSistema`, `TransaccionesCatalogo.PrefijoSistemaPorDefecto` y `@Prefijo` en V0009.

### 6.2 Perfiles y roles

| Perfil | Transacciones |
|---|---|
| `SITR - Acceder al sistema` | Iniciar sesión |
| `SITR - Administrar usuarios` | Registrar usuario |
| `SITR - Consultar incidentes` | Consultar lista, detalle e historial |
| `SITR - Gestionar ciclo de incidentes` | Confirmar aviso, registrar informe, cerrar incidente |
| `SITR - Ingestar incidentes` | Ingestar incidente |

| Rol | Perfiles |
|---|---|
| `Administrador SITRAC` | Los 5 perfiles |
| `Analista de Ciberseguridad` | Acceder, Consultar, Gestionar |
| `Auditor de Incidentes` | Acceder, Consultar |
| `Cuenta de Servicio INVGATE` | Ingestar |

La regla normativa es que cada transacción activa pertenece a un único perfil activo. V0008 lo garantiza con un índice único filtrado sobre `TbSitracPerfilTransaccion (IdTransaccion)` donde `AuditNotDeleted = 1`.

### 6.3 Tablas de seguridad

| Tabla | Función |
|---|---|
| `TbSitracModulo` | Módulos `AUTE`, `INTE`, `INCI` |
| `TbSitracTransaccion` | Catálogo de transacciones |
| `TbSitracPerfil` | Catálogo de perfiles |
| `TbSitracPerfilTransaccion` | Malla perfil ↔ transacción |
| `TbSitracRol` | Catálogo de roles |
| `TbSitracRolPerfil` | Malla rol ↔ perfil |
| `TbSitracUsuarioRol` | Asignación de roles a usuarios |

Además, V0009 migra los usuarios existentes con `Rol = 'Admin'` al rol `Administrador SITRAC`.

### 6.4 Flujo de login

```mermaid
sequenceDiagram
    participant F as Frontend
    participant C as AutenticacionControlador
    participant S as AutenticacionServicio
    participant G as SeguridadServicio
    participant R as SeguridadRepositorio
    participant D as SQL Server

    F->>C: POST /api/Auth/login
    C->>S: LoginAsync(username, password)
    S->>D: Obtener usuario por NombreUsuario
    S->>S: VerifyPassword PBKDF2
    S->>G: ObtenerTransaccionesAsync(IdUsuario)
    G->>R: ObtenerTransaccionesPorUsuarioAsync
    R->>D: UsuarioRol -> RolPerfil -> PerfilTransaccion -> Transaccion
    S->>S: GenerateJwtToken con claims
    S-->>C: LoginRespuesta
    C-->>F: 200 + token
```

Claims del JWT:

| Claim | Contenido |
|---|---|
| `nameid` | `IdUsuario` del usuario |
| `unique_name` | `NombreUsuario` |
| `role` | Valor legacy `Usuario.Rol` |
| `NombreCompleto` | Nombre mostrado en la consola |
| `transacciones` | Códigos separados por coma, para inspección |
| `transaccion` | Un claim repetido por código; consumido por las policies |

El hash de password usa PBKDF2 con SHA256, 100.000 iteraciones, salt de 16 bytes y hash de 32 bytes, almacenado como base64 de 48 bytes.

### 6.5 Policies

`Program.cs` crea una policy por cada código del catálogo:

- si `Seguridad:HabilitarAutorizacionPorTransaccion = true`, la policy exige `RequireClaim("transaccion", codigo)`;
- si es `false`, exige únicamente `RequireAuthenticatedUser()`.

Este diseño permite desactivar temporalmente la autorización fina sin quitar la autenticación.

### 6.6 Bootstrap y registro

| Endpoint | Acceso | Comportamiento |
|---|---|---|
| `POST /api/Auth/bootstrap` | Anónimo, un solo uso | Responde `403` si `Seguridad:HabilitarBootstrap = false`. Crea el usuario administrador inicial, calcula su hash PBKDF2 y le asigna `Administrador SITRAC`. Si ya existe un usuario con ese rol, responde `409 Conflict`: significa que hay un administrador real de un bootstrap anterior, no el seed inválido. No hay contraseña factory; las credenciales las define TI. |
| `POST /api/Auth/register` | Policy `SITR_AUTE_REGISTRAR_USUARIO` | Crea usuarios con `Rol = "Admin"` legacy. Acepta `NombreRol`, valida que el rol esté activo y lo asigna; si se omite, requiere asignación explícita. |
| `POST /api/Auth/login` | Anónimo | Autentica y emite JWT. |

## 7. Endpoints

| Método | Ruta | Protección |
|---|---|---|
| `POST` | `/api/Auth/login` | `AllowAnonymous` |
| `POST` | `/api/Auth/bootstrap` | `AllowAnonymous`, one-shot |
| `POST` | `/api/Auth/register` | `SITR_AUTE_REGISTRAR_USUARIO` |
| `POST` | `/api/Incidentes/invgate/webhook` | `AllowAnonymous` + header `X-Api-Key` |
| `GET` | `/api/Incidentes` | `SITR_INCI_CONSULTAR_INCIDENTES` |
| `GET` | `/api/Incidentes/{id}` | `SITR_INCI_CONSULTAR_INCIDENTE` |
| `GET` | `/api/Incidentes/{id}/historial` | `SITR_INCI_CONSULTAR_HISTORIAL` |
| `POST` | `/api/Incidentes/{id}/confirmar-aviso` | `SITR_INCI_CONFIRMAR_AVISO` |
| `POST` | `/api/Incidentes/{id}/informe` | `SITR_INCI_REGISTRAR_INFORME` |
| `POST` | `/api/Incidentes/{id}/cerrar` | `SITR_INCI_CERRAR_INCIDENTE` |

`IncidentesControlador` mantiene `[Authorize]` a nivel de clase. Por eso una petición sin token responde `401`, mientras que un token válido sin la transacción requerida responde `403`.

## 8. Flujo de incidentes

### 8.1 Ingesta INVGATE

1. INVGATE envía `POST /api/Incidentes/invgate/webhook`.
2. El controlador valida `X-Api-Key` contra `WebhookApiKey`.
3. `IIncidenteServicio.RegistrarIncidenteInvgateAsync` crea el incidente, hitos y snapshot de plazos.
4. La respuesta es `201 Created` con `Mensaje` e `Id` del incidente creado.
5. Errores internos se devuelven como mensajes genéricos; no se expone `ex.Message`.

### 8.2 Consulta y acciones

- La cola se obtiene con `GET /api/Incidentes`.
- El detalle y el historial usan `GET /api/Incidentes/{id}` y `/historial`.
- Confirmar aviso, registrar informe y cerrar son operaciones transaccionales en `IncidenteRepositorio`, con escritura de hito y evento de historial.
- El frontend calcula la prioridad en cliente a partir de gravedad, clasificación, urgencia temporal y peso del hito.

### 8.3 Procesos en segundo plano

| Servicio | Frecuencia | Función |
|---|---|---|
| `AvanzadorCicloVidaServicio` | 1 minuto | Evalúa vencimientos SLA y avanza estados/hitos de forma transaccional |
| `DespachadorNotificacionServicio` | 15 segundos | Procesa el outbox `TbSitracNotificacionLog` por canal; aplica reintentos con backoff y cancela filas de Teams cuando el webhook está deshabilitado |
| `EscalamientoSlaServicio` | 1 minuto | Evalúa reglas de escalamiento, respeta `NotificarEmail`/`NotificarTeams`, envía primero y reserva la notificación solo si el envío fue exitoso |

## 9. Datos y migraciones

Las migraciones Evolve `V0001`–`V0012` crean:

- catálogos normativos;
- tablas operativas de incidentes, hitos, SLA, informes y revisión de datos personales;
- historial de eventos;
- reglas de escalamiento y outbox de notificaciones;
- columnas de auditoría de correo, idempotencia y proveedor en `TbSitracNotificacionLog` (V0010);
- corrección de la limpieza del usuario semilla inválido de `V0007`: V0011 no eliminó el registro por un desajuste de longitud de hash y V0012 lo elimina por placeholder/prefijo+longitud, sin `DELETE` manual;
- tabla de usuarios;
- estructura y seed de módulos, transacciones, perfiles y roles.

Las migraciones ya aplicadas no se editan: los cambios posteriores se agregan como una nueva versión.

## 10. Configuración

| Sección | Uso |
|---|---|
| `ConnectionStrings:SitracConnection` | Cadena de conexión a SQL Server |
| `JwtSettings` | `SecretKey`, `Issuer`, `Audience`, `ExpirationHours` |
| `WebhookApiKey` | API key del webhook INVGATE |
| `GraphConfig` | Tenant, cliente, secreto, buzón remitente, destinatario opcional y parámetros de reintento |
| `TeamsConfig` | Habilitación, WebhookUrl, umbral y timeout |
| `FrontendSettings` | URL base usada en correos y orígenes CORS permitidos |
| `Seguridad` | `PrefijoSistema`, `HabilitarAutorizacionPorTransaccion` y `HabilitarBootstrap` |

En Docker Compose la API usa variables de entorno, en particular:

- `ASPNETCORE_URLS=http://+:8080`;
- `ConnectionStrings__SitracConnection=Server=sqlserver;...`;
- `JwtSettings__*`;
- `WebhookApiKey`;
- `GraphConfig__*` y `TeamsConfig__*`, sin secretos versionados;
- `FrontendSettings__BaseUrl` y `FrontendSettings__AllowedOrigins__*`;
- `Seguridad__HabilitarBootstrap`.

La plantilla `.env.example` documenta todas las variables de Docker Compose con marcadores `CAMBIAR_*` (no son secretos reales). `JwtSettings__SecretKey` y `WebhookApiKey` deben reemplazarse antes de operar: la API falla en el arranque si falta la clave JWT y el webhook responde `401` si falta la API key. `ASPNETCORE_ENVIRONMENT=Development` habilita Swagger en `/swagger`; en `Production` responde `404`. `GraphConfig__TenantId`, `GraphConfig__ClientId` y `GraphConfig__ClientSecret` se entregan desde un secret store o variables de entorno. `ConfiguracionGraph.EstaConfigurado()` rechaza los marcadores `CAMBIAR_*` y exige solo credenciales y buzón remitente; `DestinatarioCorreo` es opcional y, cuando está vacío, `NotificacionServicio` resuelve los correos desde `TbSitracResponsable` (`IndEsDelegadoCiberseguridad = 1`, `AuditNotDeleted = 1`). El cliente Graph se construye solo con la configuración válida; si falta configuración, registra el error y devuelve `ResultadoEnvio.Fallo` sin impedir el arranque de la API.

## 11. Despliegue local

### Docker Compose

| Servicio | Puerto host | Función |
|---|---|---|
| `sitrac-api` | `5117` | API SITRAC |
| `sqlserver` | `1433` | SQL Server 2022 |

La imagen de la API es multi-stage: compila con el SDK 10.0 y publica con el runtime ASP.NET 10.0. Copia además los scripts de Evolve a `/Sitrac.MigracionBd/Scripts`.

Secuencia recomendada:

```bash
cp .env.example .env
# reemplazar los marcadores CAMBIAR_* en .env
docker compose config
docker compose up --build -d
docker compose ps
docker compose logs -f sitrac-api
```

La API ejecuta Evolve al arrancar, incluida V0012; antes del bootstrap verificar que `admin` (`IdUsuario = 1`) ya no existe. Verificar `/swagger/index.html` solo con `Development`. Tras el bootstrap inicial, fijar `Seguridad__HabilitarBootstrap=false` y recrear la API con `docker compose up -d --force-recreate sitrac-api`.

### Ejecución local con .NET

El perfil `http` de `launchSettings.json` usa `http://127.0.0.1:5117`. El perfil `https` usa `https://localhost:7265;http://127.0.0.1:5117`. Ejecute la API desde `Sitrac.Servidor/`: `Program.cs` resuelve `../Sitrac.MigracionBd/Scripts` relativo al directorio de trabajo.

### Frontend

- URL base de la API: `http://127.0.0.1:5117/api`, definida una sola vez en `js/api.js`.
- Override opcional: `window.SITRAC_API_BASE_URL`, con ejemplo en `js/config.example.js`.
- Orígenes CORS configurados en `FrontendSettings:AllowedOrigins`, con fallback local cuando el arreglo está vacío.
- `login.js` reutiliza `SitracAPI.login`; el token se guarda en `localStorage` como `sitrac_token`.

## 12. Manejo de errores y observabilidad

- Respuestas 500 usan mensajes genéricos; no se devuelve `ex.Message`.
- El login registra un warning cuando un usuario autentica sin transacciones asignadas.
- El rate limiter devuelve `429` cuando se supera el límite.
- La API key inválida del webhook devuelve `401`.
- La migración V0009 falla explícitamente si los conteos de transacciones, perfiles, roles o asignaciones no coinciden con lo esperado.
- Microsoft Graph puede devolver `401` (credenciales inválidas/expiradas), `403` (falta `Mail.Send`/Admin Consent o Application Access Policy restrictiva), `404` (`RemitenteUpn` sin buzón/licencia) o `429` (throttling); el outbox registra el error y aplica backoff.

## 13. Decisiones de diseño

| Decisión | Justificación |
|---|---|
| Capas separadas | Aísla reglas de negocio de persistencia y transporte HTTP |
| Dapper en lugar de ORM | Control explícito del SQL y de las transacciones críticas |
| Claims por transacción | Permite autorización fina sin consultar la base en cada request |
| Policies generadas desde el catálogo | Agregar una transacción no requiere modificar `Program.cs` |
| Flag de autorización por transacción | Permite degradar temporalmente a “solo autenticado” sin desactivar JWT |
| Índice único de transacción activa | Cumple la regla normativa de perfil único por transacción |
| Webhook con API key | INVGATE no participa del flujo JWT de usuarios |
| Microsoft Graph App-Only | El correo corporativo usa `sendMail` con permisos de aplicación, sin SMTP ni credenciales de buzón interactivo |
| Bootstrap one-shot | Permite crear el primer administrador con hash válido sin dejar un registro semilla inutilizable |

## 14. Limitaciones y trabajo futuro

- El prefijo `SITR` es provisorio; un cambio requiere actualizar configuración, catálogo C#, seed SQL y una migración para datos ya aplicados.
- El perfil `SITR - Gestionar ciclo de incidentes` está pendiente de validación con Key User.
- `POST /api/Auth/bootstrap` es anónimo; configurar `Seguridad:HabilitarBootstrap = false` y recrear la API después del despliegue inicial.
- `POST /api/Auth/register` asigna `NombreRol` cuando se informa; si se omite, el usuario necesita asignación explícita para recibir transacciones.
- V0012 elimina el usuario semilla de V0007 (`IdUsuario = 1`) si conserva el placeholder o un hash con el prefijo y longitud de los valores sembrados en V0007/V0011; verificar en bases ya migradas antes del bootstrap, sin ejecutar `DELETE` manual. Un `409` indica administrador real preexistente, no contraseña factory.
- Los secretos se entregan por `.env`/user-secrets y deben rotarse en producción.
- Las credenciales de Graph (`Mail.Send`, buzón de `RemitenteUpn`) deben validarse antes de despliegue; sin `GraphConfig` completo el envío de correo falla de forma controlada.
- CORS y la URL base del frontend son parametrizables para UltraPort.
- No existe una suite de pruebas automatizadas en el repositorio; la cobertura planificada está en `PLAN_DE_PRUEBAS.md` y la validación actual es compilación más pruebas manuales.

## 15. Archivos de referencia

| Archivo | Contenido relevante |
|---|---|
| `Sitrac.Servidor/Program.cs` | DI, JWT, policies, CORS, rate limiting, migraciones |
| `Sitrac.Servidor/appsettings.json` | Configuración local y sección `Seguridad` |
| `Sitrac.Servidor/Controllers/AutenticacionControlador.cs` | Login, register y bootstrap |
| `Sitrac.Servidor/Controllers/IncidentesControlador.cs` | Webhook y endpoints protegidos |
| `Sitrac.Servicio/NotificacionServicio.cs` | Envío de correo por Microsoft Graph, resolución de destinatarios y notificaciones Teams |
| `Sitrac.Servicio/DespachadorNotificacionServicio.cs` | Procesamiento del outbox por canal y reintentos |
| `Sitrac.Servicio/EscalamientoSlaServicio.cs` | Envío y reserva de alertas de escalamiento |
| `Sitrac.Servicio/Configuration/ConfiguracionGraph.cs` | Opciones y validación de configuración Graph |
| `Sitrac.Servicio/AutenticacionServicio.cs` | Emisión de JWT y claims de transacciones |
| `Sitrac.Servicio/Seguridad/TransaccionesCatalogo.cs` | Catálogo de transacciones |
| `Sitrac.Servicio/SeguridadServicio.cs` | Resolución de roles y transacciones |
| `Sitrac.Repositorio/SeguridadRepositorio.cs` | Consultas SQL de seguridad |
| `Sitrac.Repositorio/RegistroNotificacionRepositorio.cs` | Outbox con reintentos, auditoría de correo e idempotencia |
| `Sitrac.Repositorio/ResponsableRepositorio.cs` | Correos activos y delegados de ciberseguridad |
| `Sitrac.MigracionBd/Scripts/V0008__EstructuraTransaccionesPerfilesRoles.sql` | Estructura de seguridad |
| `Sitrac.MigracionBd/Scripts/V0009__SeedTransaccionesPerfilesRoles.sql` | Seed y reglas normativas |
| `Sitrac.MigracionBd/Scripts/V0010__MejorasOutboxYDestinatariosGraph.sql` | Auditoría de correo e índice de idempotencia |
| `Sitrac.MigracionBd/Scripts/V0011__LimpiezaUsuarioSemillaInvalido.sql` | Intento de limpieza del usuario semilla (desajuste de hash) |
| `Sitrac.MigracionBd/Scripts/V0012__CorreccionLimpiezaUsuarioSemilla.sql` | Corrección de la limpieza del usuario semilla |
| `.env.example` | Variables de entorno para Docker Compose |
| `Sitrac.Frontend/js/api.js` | Cliente HTTP y token |
| `Sitrac.Frontend/js/config.example.js` | Ejemplo de override de URL base de API |
| `Sitrac.Frontend/js/login.js` | Flujo de login del frontend |
| `MANUAL.md` | Instalación, configuración, bootstrap, operación y verificación manual |
| `DOCKER.md` | Variables de Compose, arranque, bootstrap con V0012 y troubleshooting |
| `PLAN_DE_PRUEBAS.md` | Tipos de prueba, casos funcionales/no funcionales y criterios de aprobación |
| `DOCUMENTO_DE_INICIO.md` | Contexto, objetivos medibles, alcance y criterios de éxito |
| `PRODUCT_VISION.md` | Visión, beneficio, diferenciador y métricas de producto |
| `CASOS_DE_USO.md` | Actores y flujos funcionales |
| `DIAGRAMAS_UML.md` | Diagramas Mermaid de casos de uso, clases y secuencia |
| `AGENTS.md` | Convenciones de código, comandos, secretos y reglas para agentes |
| `README.md` / `README.en.md` | Resumen general del proyecto y ejecución local |
