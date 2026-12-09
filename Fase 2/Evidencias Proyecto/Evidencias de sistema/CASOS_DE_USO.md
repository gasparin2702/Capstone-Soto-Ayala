# Casos de uso — SITRAC-ANCI

## 1. Actores

| Actor | Descripción |
| --- | --- |
| INVGATE | Sistema externo que envía incidentes por webhook con API key |
| Analista de Ciberseguridad | Gestiona avisos, informes y cierre del incidente |
| Administrador SITRAC | Crea usuarios y tiene las 9 transacciones |
| Auditor de Incidentes | Consulta incidentes e historial sin gestionar el ciclo |
| Cuenta de Servicio INVGATE | Solo ingesta de incidentes |
| Sistema SITRAC | Calcula plazos, prioridad, notifica y avanza estados |

## 2. Catálogo resumido

| ID | Caso de uso | Actor principal | Transacción |
| --- | --- | --- | --- |
| UC-01 | Ingestar incidente desde INVGATE | INVGATE | `SITR_INTE_INGESTAR_INCIDENTE` / API key |
| UC-02 | Iniciar sesión | Analista/Administrador/Auditor | `SITR_AUTE_INICIAR_SESION` |
| UC-03 | Crear administrador inicial | Administrador TI | Bootstrap anónimo one-shot |
| UC-04 | Registrar usuario | Administrador | `SITR_AUTE_REGISTRAR_USUARIO` |
| UC-05 | Consultar incidentes e historial | Analista/Auditor | `SITR_INCI_CONSULTAR_*` |
| UC-06 | Confirmar aviso temprano | Analista | `SITR_INCI_CONFIRMAR_AVISO` |
| UC-07 | Registrar informe preliminar/final | Analista | `SITR_INCI_REGISTRAR_INFORME` |
| UC-08 | Cerrar incidente | Analista | `SITR_INCI_CERRAR_INCIDENTE` |
| UC-09 | Notificar y escalar por SLA | Sistema | Interno |

## 3. UC-01 — Ingestar incidente desde INVGATE

- **Precondición:** `WebhookApiKey` configurada y catálogos sembrados.
- **Flujo:**
  1. INVGATE envía `POST /api/Incidentes/invgate/webhook` con `X-Api-Key` y el contrato `CrearIncidenteSolicitud`.
  2. El controlador valida la API key; si falla, responde `401`.
  3. El servicio calcula plazos desde `fechaTomaConocimiento`, crea incidente, snapshot SLA e hito 1.
  4. El sistema calcula prioridad y encola notificaciones Email/Teams; si el score ≥ 30, envía de inmediato.
  5. La API responde `201 Created` con `Mensaje` e `Id`.
- **Postcondición:** Incidente en estado 1 con hito de aviso pendiente y auditoría de notificación.
- **Regla:** No hay deduplicación por `codigoTicketInvgate`.

## 4. UC-03 — Crear administrador inicial

- **Precondición:** `Seguridad__HabilitarBootstrap=true`; V0012 aplicada; no existe administrador real.
- **Flujo:**
  1. TI envía `POST /api/Auth/bootstrap` con usuario, contraseña y nombre completo definidos internamente.
  2. Si el flag está apagado, responde `403`.
  3. Si ya existe un usuario con rol `Administrador SITRAC`, responde `409`.
  4. El sistema crea el usuario con hash PBKDF2 válido y asigna el rol.
- **Postcondición:** Existe un administrador operativo. Luego se deshabilita el flag.
- **Regla:** No hay contraseña factory; `admin` de V0007 es inválido y V0012 lo elimina.

## 5. UC-02 — Iniciar sesión

- **Precondición:** Usuario creado por bootstrap o registro con rol asignado.
- **Flujo:**
  1. El usuario envía `POST /api/Auth/login`.
  2. El servicio verifica PBKDF2-SHA256 con 100.000 iteraciones.
  3. Obtiene las transacciones activas del usuario desde BD.
  4. Emite JWT con claims `nameid`, `unique_name`, `role`, `NombreCompleto`, `transacciones` y una claim `transaccion` por código.
- **Postcondición:** Token vigente según `JwtSettings__ExpirationHours`.

## 6. UC-05 a UC-08 — Gestión del ciclo

| Caso | Precondición | Acción | Resultado |
| --- | --- | --- | --- |
| UC-05 | Token vigente | `GET /api/Incidentes`, `/{id}` o `/{id}/historial` | Lista, detalle o historial; `403` sin transacción |
| UC-06 | Estado 1 e hito 1 pendiente | `POST /{id}/confirmar-aviso` con comentario de 15–500 chars | Hito 1 cumplido, hito 2 creado, estado 2 |
| UC-07 (P) | Estado 2 e hito 2 pendiente | `POST /{id}/informe` con `Tipo=P` | Informe preliminar, hito 3 creado, estado 3 |
| UC-07 (F) | Estado 3 e hito 3 pendiente | `POST /{id}/informe` con `Tipo=F` | Informe final, hito 3 cumplido |
| UC-08 | Estado 3 e hito final cumplido | `POST /{id}/cerrar` | Estado 4 |

## 7. UC-09 — Notificación y escalamiento

- **Precondición:** Incidente con hito o regla de escalamiento aplicable.
- **Flujo:**
  1. El despachador procesa `TbSitracNotificacionLog` cada 15 s.
  2. El servicio de escalamiento evalúa reglas cada 1 minuto y respeta `NotificarEmail`/`NotificarTeams`.
  3. Graph Envía correo con `POST /users/{RemitenteUpn}/sendMail`; Teams usa incoming webhook si está habilitado.
  4. El sistema registra resultado, idempotencia y reintentos con backoff.
- **Postcondición:** Cada intento queda trazado; el envío exitoso reserva la notificación.
