# Documento de inicio del proyecto SITRAC-ANCI

## 1. Identificación

| Campo | Valor |
| --- | --- |
| Proyecto | SITRAC-ANCI: Sistema de Trazabilidad y Notificación Automática de Incidentes de Ciberseguridad a la ANCI |
| Asignatura | CAPSTONE 2026, PTY4614 |
| Institución | DuocUC, sede Valparaíso |
| Empresa mandante | UltraPort |
| Docente guía | María Ignacia Cobo |
| Equipo | Rodrigo Ayala López (Gestión de Proyecto y Cumplimiento Normativo); Benjamín Soto Aguilar (Desarrollo Backend, arquitectura y pruebas) |
| Metodología | Scrum, agosto–diciembre 2026, seguimiento en Trello |
| Fecha de este documento | 29-11-2026 |

## 2. Contexto y problema

La Ley N° 21.663 obliga a reportar incidentes de ciberseguridad en plazos estrictos: aviso temprano en ≤ 3 h, informe preliminar en 72 h para organizaciones esenciales o 24 h para OIV, e informe final en 15 días. UltraPort necesita reducir el riesgo de incumplimiento y contar con evidencia verificable de cada reporte realizado.

Actualmente la recepción de incidentes, el seguimiento de plazos y las notificaciones no están centralizados en una herramienta trazable, lo que dificulta demostrar cuándo se tomó conocimiento, cuándo se envió cada hito y quién aprobó cada acción.

## 3. Objetivos

### Objetivo general

Implementar una aplicación web que reciba incidentes desde INVGATE, calcule y conserve los plazos normativos, registre hitos e historial, notifique a los responsables y permita gestionar el ciclo completo de reporte a la ANCI.

### Objetivos específicos y medibles

1. Reducir el tiempo de registro de un aviso desde INVGATE a menos de 1 minuto mediante un webhook autenticado con API key.
2. Calcular automáticamente el snapshot de plazos: 3 h para aviso, 72 h/24 h para preliminar según clasificación y 15 días para informe final, con 100% de los incidentes persistidos con esos valores.
3. Registrar 3 hitos por incidente (aviso, preliminar y final) y un evento de historial por cada transición de estado.
4. Enviar notificaciones por Microsoft Graph App-Only y Teams, con reintentos e idempotencia, dejando una fila de auditoría por intento en `TbSitracNotificacionLog`.
5. Proteger los endpoints con JWT y autorización por 9 transacciones `SITR_*`, con `401` sin token y `403` sin la transacción requerida.
6. Permitir el acceso inicial mediante un bootstrap anónimo de un solo uso que elimina el usuario semilla inválido de V0007/V0011 a través de V0012 y crea un administrador con hash PBKDF2 válido.
7. Documentar instalación, arquitectura, casos de uso, UML, despliegue Docker, plan de pruebas y verificación manual.

## 4. Alcance

### Incluido

- Webhook INVGATE con `X-Api-Key`.
- API REST en .NET 10 con capas Servidor/Servicio/Repositorio/AccesoDatos.
- SQL Server 2022 con migraciones Evolve `V0001`–`V0012`.
- Cálculo de prioridad, SLA, hitos, historial y cierre automático.
- Autenticación JWT, roles, perfiles y transacciones.
- Correo Microsoft Graph App-Only y notificaciones Teams opcionales.
- Frontend web para login y gestión operativa.
- Docker Compose para SQL Server y API.

### Excluido

- Aplicación móvil o demo móvil.
- Deduplicación por `codigoTicketInvgate`.
- SMTP, MailKit o capturadores de correo locales.
- Integración real con credenciales INVGATE/Graph hasta que UltraPort las entregue.
- Gestión de falsos positivos y revisión de datos personales en una versión posterior.

## 5. Entregables

| Entregable | Archivo principal |
| --- | --- |
| Documento de inicio | `DOCUMENTO_DE_INICIO.md` |
| Visión del producto | `PRODUCT_VISION.md` |
| Casos de uso | `CASOS_DE_USO.md` |
| Diagramas UML | `DIAGRAMAS_UML.md` |
| Documento Docker | `DOCKER.md` |
| Manual técnico y operativo | `MANUAL.md` |
| Arquitectura | `ARCHITECTURE.md` |
| Plan de pruebas | `PLAN_DE_PRUEBAS.md` |
| Código fuente y migraciones | `Sitrac.sln`, `Sitrac.MigracionBd/Scripts/` |

## 6. Supuestos y restricciones

- Los plazos se calculan desde `fechaTomaConocimiento` entregada por INVGATE.
- La clasificación 1 corresponde a Esencial y la 2 a OIV.
- El correo se envía solo mediante Microsoft Graph App-Only; no se reintroducirá SMTP.
- El webhook mantiene API key porque es un contrato con INVGATE; no se convertirá a JWT-only.
- Las migraciones ya aplicadas no se editan; los cambios van en versiones nuevas, actualmente `V0013` en adelante.
- Los secretos se entregan por `.env`/user-secrets y nunca se versionan.
- No hay contraseña de fábrica operativa: `Admin123!` en V0007 es solo un comentario histórico.

## 7. Criterios de éxito

- `docker compose up --build -d` levanta SQL Server y API sin errores de migración.
- Un ticket INVGATE genera `201`, incidente en estado 1 y snapshot SLA correcto.
- El ciclo confirmar aviso → informe preliminar → informe final → cerrar termina en estado 4 con hitos e historial completos.
- Bootstrap responde `200` una vez, `409` al repetirse y `403` con el flag deshabilitado.
- Los endpoints protegidos responden `401` sin token y `403` sin la transacción correspondiente.
- `Admin123!` no permite login; el usuario semilla queda eliminado por V0012.
- La documentación de evaluación existe y describe el estado real del sistema.

## 8. Riesgos

| Riesgo | Mitigación |
| --- | --- |
| Credenciales INVGATE/Graph pendientes | Configuración por secret store; Graph rechaza marcadores `CAMBIAR_*` |
| Bootstrap anónimo | Un solo uso y `Seguridad__HabilitarBootstrap=false` tras el despliegue inicial |
| Usuario semilla inválido | V0012 elimina roles y usuario; verificación SQL antes del bootstrap |
| Sin suite automatizada | Plan de pruebas y verificación manual en `MANUAL.md` |
| Cambio del prefijo `SITR` | Centralizado en configuración, catálogo y seed SQL; requiere nueva migración |
