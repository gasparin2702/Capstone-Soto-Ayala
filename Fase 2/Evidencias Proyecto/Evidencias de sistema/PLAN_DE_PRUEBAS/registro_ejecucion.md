# Registro de Ejecución de Pruebas — SITRAC-ANCI

- **Fecha de ejecución:** 2026-12-01
- **Responsable:** Benjamín Soto / Rodrigo Ayala
- **Entorno:** Local Docker Compose (`sitrac_api` .NET 10 + `sitrac_sqlserver` 2022, `ASPNETCORE_ENVIRONMENT=Development`)
- **Versión / Migraciones:** `V0001`–`V0012`

## Matriz Completa (`CP-01` a `CP-43`)

| ID | Bloque | Descripción | Ejecutable ahora | Estado | Evidencia | Motivo / Observaciones |
| :--- | :--- | :--- | :---: | :---: | :--- | :--- |
| **CP-01** | 5.1 Arranque | Config, `up --build`, `ps` y migraciones `V0001`–`V0012` | Sí | REALIZADO | `CP-01_docker_logs.png` | |
| **CP-02** | 5.1 Arranque | Reinicio idempotente `restart sitrac-api` | Sí | REALIZADO | `CP-02_restart_idempotente.png` | |
| **CP-03** | 5.1 Arranque | Catálogos de seguridad en SQL (`9` tx, `5` perfiles, `4` roles) | Sí | REALIZADO | `CP-03_sql_seguridad.png` | |
| **CP-04** | 5.1 Arranque | Limpieza de seed `admin` por `V0012` | Sí | REALIZADO | `CP-04_sql_limpieza_seed.png` | |
| **CP-05** | 5.1 Arranque | Variables `.env`, Swagger `200` en `Development` | Sí | REALIZADO | `CP-05_swagger_dev.png` | Probar `Production` solo si se cambia `.env` y recrea `sitrac-api` |
| **CP-06** | 5.2 Auth | Bootstrap inicial (`200 OK`) | Sí | REALIZADO | `CP-06_bootstrap_ok.png` | |
| **CP-07** | 5.2 Auth | Repetición (`409`) y bootstrap deshabilitado (`403`) | Sí | REALIZADO | `CP-07_bootstrap_bloqueo.png` | |
| **CP-08** | 5.2 Auth | Login (`200 OK`) y claims JWT | Sí | REALIZADO | `CP-08_login_jwt.png` | |
| **CP-09** | 5.2 Auth | Credenciales inválidas (`401`) | Sí | REALIZADO | `CP-09_login_invalido.png` | |
| **CP-10** | 5.2 Auth | Registro con rol válido, inválido y sin rol | Sí | REALIZADO | `CP-10_register_roles.png` | |
| **CP-11** | 5.2 Auth | Acceso sin token, manipulado, expirado o issuer/audience erróneo (`401`) | Sí | REALIZADO | `CP-11_sin_token_401.png` | |
| **CP-12** | 5.2 Auth | Autorización por transacción (`403` sin permiso vs `200`/`400` con permiso) | Sí | REALIZADO | `CP-12_rbac_403.png` | |
| **CP-13** | 5.2 Auth | Rate limiting (`100` ok, `101` -> `429`) | Sí | REALIZADO | `CP-13_rate_limit_429.png` | |
| **CP-14** | 5.2 Auth | CORS permitido en `5500` y rechazado en otro origen | Sí | REALIZADO | `CP-14_cors.png` | |
| **CP-15** | 5.3 Webhook | Ingesta INVGATE válida (`201`) y SLA Esencial (`3h/72h/15d`) | Sí | REALIZADO | `CP-15_webhook_201.png` | |
| **CP-16** | 5.3 Webhook | Webhook sin `X-Api-Key`, clave inválida o vacía (`401`) | Sí | REALIZADO | `CP-16_webhook_401.png` | |
| **CP-17** | 5.3 Webhook | Clasificación o gravedad inválida (`500` genérico) | Sí | REALIZADO | `CP-17_webhook_500_generico.png` | Comportamiento conocido documentado |
| **CP-18** | 5.3 Webhook | Ticket repetido sin deduplicación (`201` segundo incidente) | Sí | REALIZADO | `CP-18_webhook_duplicado.png` | Comportamiento conocido documentado |
| **CP-19** | 5.3 Webhook | Incidente crítico (score >=30) vs no crítico en outbox | Parcial | PENDIENTE | `CP-19_critico_vs_normal.png` | Sin envío externo real Graph/Teams por marcadores `CAMBIAR_*` |
| **CP-20** | 5.3 Webhook | Ingesta OIV (`3h/24h/15d`) | Sí | REALIZADO | `CP-20_webhook_oiv.png` | |
| **CP-21** | 5.4 Ciclo | Confirmar aviso (`Estado 1 -> 2`) | Sí | REALIZADO | `CP-21_confirmar_aviso.png` | |
| **CP-22** | 5.4 Ciclo | Validaciones negativas en confirmar aviso (`400`/`404`) | Sí | REALIZADO | `CP-22_validaciones_aviso.png` | |
| **CP-23** | 5.4 Ciclo | Registrar informe preliminar (`Estado 2 -> 3`) | Sí | REALIZADO | `CP-23_informe_preliminar.png` | |
| **CP-24** | 5.4 Ciclo | Validaciones negativas en informe (`400`/`404`) | Sí | REALIZADO | `CP-24_validaciones_informe.png` | |
| **CP-25** | 5.4 Ciclo | Registrar informe final (`Hito 3 Cumplido`) | Sí | FAIL | `CP-25_informe_final.png` | `POST /informe` tipo `F` devolvió HTTP 500; ver observación crítica |
| **CP-26** | 5.4 Ciclo | Cerrar incidente (`Estado 3 -> 4`) | Sí | BLOQUEADA | `CP-26_cierre_incidente.png` | Bloqueada por fallo de CP-25 (no se registró informe final) |
| **CP-27** | 5.4 Ciclo | Validaciones negativas en cierre (`400`/`404`) | Sí | REALIZADO | `CP-27_validaciones_cierre.png` | |
| **CP-28** | 5.4 Ciclo | Consultar lista, detalle e historial (`200` / `404`) | Sí | REALIZADO | `CP-28_consulta_historial.png` | |
| **CP-29** | 5.5 Workers | Avance automático estado `1 -> 2` por vencimiento de 3 h | Diferida | OMITIDA | — | Requiere incidente con `FechaTomaConocimiento` antigua o espera de ciclo de worker |
| **CP-30** | 5.5 Workers | Avance automático estado `2 -> 3` por vencimiento preliminar | Diferida | OMITIDA | — | Requiere ajustar fecha/estado en BD o esperar ciclo de worker |
| **CP-31** | 5.5 Workers | Cierre automático estado `3 -> 4` por vencimiento de 15 d | Diferida | OMITIDA | — | Requiere ajustar fecha/estado en BD o esperar ciclo de worker |
| **CP-32** | 5.5 Workers | Escalamiento SLA por regla y reserva de notificación | Diferida | OMITIDA | — | Requiere configurar regla/hito próximo a vencer y canal activo |
| **CP-33** | 5.5 Workers | No reenvío mientras reserva vigente (`RepetirCadaMinutos` null) | Diferida | OMITIDA | — | Depende de CP-32 y segundo ciclo del worker |
| **CP-34** | 5.6 Notif | Outbox en `TbSitracNotificacionLog` (`Pendiente` -> procesada) | Sí | REALIZADO | `CP-34_sql_outbox.png` | |
| **CP-35** | 5.6 Notif | Envío real Microsoft Graph (`POST /users/{upn}/sendMail`) | No | OMITIDA | — | `GraphConfig__*` mantiene marcadores `CAMBIAR_*` y no hay credenciales Azure/Graph |
| **CP-36** | 5.6 Notif | Rechazo seguro de marcadores `CAMBIAR_*` en Graph | Sí | REALIZADO | `CP-36_graph_marcadores.png` | |
| **CP-37** | 5.6 Notif | Resolución de destinatarios delegados en envío real Graph | No | OMITIDA | — | Depende de credenciales Graph reales (`CP-35`) |
| **CP-38** | 5.6 Notif | Reintentos / backoff / `Retry-After` ante fallo `429`/`503` Graph | No | OMITIDA | — | Requiere endpoint mock/simulador Graph o credenciales reales |
| **CP-39** | 5.6 Notif | Teams deshabilitado (`Cancelada`) y umbral de prioridad | Parcial | REALIZADO | `CP-39_teams_cancelada.png` | Se valida `Cancelada` con `TeamsConfig__Habilitado=false`; webhook real omitido sin URL |
| **CP-40** | 5.6 Notif | Índice único de `IdempotenciaKey` en `TbSitracNotificacionLog` | Sí | REALIZADO | `CP-40_idempotencia_sql.png` | |
| **CP-41** | 5.7 Front | Login en `http://127.0.0.1:5500/login.html` | Sí | REALIZADO | `CP-41_frontend_login.png` | Requiere servidor estático en puerto `5500` |
| **CP-42** | 5.7 Front | Consola operativa (`index.html`), incidentes e historial | Sí | REALIZADO | `CP-42_frontend_consola.png` | |
| **CP-43** | 5.7 Front | CORS fuera de `5500` y enlaces `{BaseUrl}/index.html?idIncidente=` | Diferida | OMITIDA | `CP-43_cors_link.png` | enlace en correo real omitido sin Graph |