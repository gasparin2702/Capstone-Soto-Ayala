# Diagramas UML — SITRAC-ANCI

Los diagramas usan Mermaid para integrarse directamente en Markdown. Complementan la documentación de [`ARCHITECTURE.md`](ARCHITECTURE.md) y [`CASOS_DE_USO.md`](CASOS_DE_USO.md).

## 1. Diagrama de casos de uso

```mermaid
flowchart LR
    ANALISTA[Analista de Ciberseguridad] --> U05[Consultar incidentes]
    ANALISTA --> U06[Confirmar aviso]
    ANALISTA --> U07[Registrar informe]
    ANALISTA --> U08[Cerrar incidente]
    AUDITOR[Auditor de Incidentes] --> U05
    ADMIN[Administrador SITRAC] --> U04[Registrar usuario]
    ADMIN --> U03[Bootstrap inicial]
    INVGATE[INVGATE] --> U01[Ingestar incidente]
    SISTEMA[Sistema SITRAC] --> U09[Notificar y escalar]
```

## 2. Diagrama de clases simplificado

```mermaid
classDiagram
    class AutenticacionControlador {
        +Login(request) IActionResult
        +Bootstrap(request) IActionResult
        +Register(request) IActionResult
    }
    class IncidentesControlador {
        +Webhook(request, apiKey) IActionResult
        +Listar() IActionResult
        +Obtener(id) IActionResult
        +Historial(id) IActionResult
        +ConfirmarAviso(id, request) IActionResult
        +Informe(id, request) IActionResult
        +Cerrar(id, request) IActionResult
    }
    class AutenticacionServicio {
        +LoginAsync(username, password)
        +RegistrarAsync(request)
        +VerifyPassword(password, hash)
    }
    class IncidenteServicio {
        +RegistrarIncidenteInvgateAsync(request)
        +ConfirmarAvisoAsync(id, comentario)
        +RegistrarInformeAsync(id, request)
        +CerrarIncidenteAsync(id, comentario)
    }
    class SeguridadServicio {
        +ObtenerTransaccionesAsync(idUsuario)
        +ExisteAdministradorInicialAsync()
        +AsignarAdministradorAsync(idUsuario)
    }
    class NotificacionServicio {
        +EnviarCorreoAsync(mensaje)
        +EnviarTeamsAsync(mensaje)
    }
    class IncidenteRepositorio {
        +CrearIncidenteTransaccional(datos)
        +ConfirmarAviso(id, comentario)
        +RegistrarInforme(id, datos)
        +Cerrar(id, comentario)
    }
    class SeguridadRepositorio {
        +ObtenerUsuarioPorNombre(nombre)
        +ObtenerTransacciones(idUsuario)
        +ExisteUsuarioConRol(nombreRol)
        +CrearUsuario(datos)
        +AsignarRol(idUsuario, nombreRol)
    }
    class RegistroNotificacionRepositorio {
        +Encolar(mensaje)
        +ObtenerPendientes(canal)
        +MarcarResultado(id, estado, idMensaje)
    }
    class Incidente {
        +Id
        +CodigoTicketInvgate
        +FechaTomaConocimiento
        +CodTipoEstadoIncidente
    }
    class Hito {
        +Id
        +IdIncidente
        +CodTipoHito
        +Estado
    }
    class PlazoSla {
        +IdIncidente
        +HorasAviso
        +HorasPreliminar
        +DiasFinal
    }
    class NotificacionLog {
        +Id
        +Canal
        +Estado
        +IdempotenciaKey
    }

    AutenticacionControlador --> AutenticacionServicio
    IncidentesControlador --> IncidenteServicio
    IncidentesControlador --> SeguridadServicio
    AutenticacionServicio --> SeguridadRepositorio
    IncidenteServicio --> IncidenteRepositorio
    IncidenteServicio --> NotificacionServicio
    NotificacionServicio --> RegistroNotificacionRepositorio
    IncidenteRepositorio --> Incidente
    IncidenteRepositorio --> Hito
    IncidenteRepositorio --> PlazoSla
    RegistroNotificacionRepositorio --> NotificacionLog
```

## 3. Diagrama de secuencia — Ingesta y notificación

```mermaid
sequenceDiagram
    participant INV as INVGATE
    participant API as IncidentesControlador
    participant SVC as IncidenteServicio
    participant REPO as IncidenteRepositorio
    participant NOT as NotificacionServicio
    participant OUT as TbSitracNotificacionLog
    participant GRAPH as Microsoft Graph

    INV->>API: POST webhook + X-Api-Key
    API->>API: Validar API key
    API->>SVC: RegistrarIncidenteInvgateAsync
    SVC->>SVC: Calcular SLA y prioridad
    SVC->>REPO: Crear incidente + hito + historial (transacción)
    SVC->>OUT: Encolar Email/Teams
    alt Prioridad >= 30
        SVC->>NOT: Enviar inmediato
        NOT->>GRAPH: POST /users/{upn}/sendMail
    else Prioridad < 30
        OUT->>NOT: Despachador cada 15 s
        NOT->>GRAPH: POST /users/{upn}/sendMail
    end
    API-->>INV: 201 Created con Id
```

## 4. Diagrama de secuencia — Bootstrap, login y autorización

```mermaid
sequenceDiagram
    participant TI as Administrador TI
    participant API as AutenticacionControlador
    participant AUTH as AutenticacionServicio
    participant SEG as SeguridadServicio/Repositorio
    participant BD as SQL Server DbSitrac

    Note over BD: Evolve aplicó V0012 y eliminó el seed inválido
    TI->>API: POST /api/Auth/bootstrap
    API->>SEG: ExisteAdministradorInicialAsync()
    SEG->>BD: SELECT usuario con rol Administrador SITRAC
    BD-->>SEG: 0 filas
    API->>AUTH: Crear administrador con hash PBKDF2
    AUTH->>BD: INSERT usuario + TbSitracUsuarioRol
    API-->>TI: 200
    TI->>API: POST /api/Auth/login
    API->>AUTH: Verificar password y obtener transacciones
    AUTH-->>TI: JWT con claims transaccion
    TI->>API: GET /api/Incidentes con Bearer
    API->>API: Policy SITR_INCI_CONSULTAR_INCIDENTES
    API-->>TI: 200 o 403
```
