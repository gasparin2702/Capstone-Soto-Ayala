# Product Vision — SITRAC-ANCI

## Product statement

Para los equipos de ciberseguridad y los responsables de UltraPort que deben reportar incidentes a la ANCI bajo la Ley N° 21.663, SITRAC-ANCI es una consola web que recibe incidentes desde INVGATE, calcula plazos, registra hitos e historial y notifica a los responsables, permitiendo cumplir y demostrar cada reporte en plazo. A diferencia de un seguimiento manual en correos o planillas, el producto conserva trazabilidad verificable, autorización por transacción y notificaciones con reintentos e idempotencia.

## Campo

| Campo | Contenido |
| --- | --- |
| Para quién | Equipo de ciberseguridad, analistas, auditores y responsables de UltraPort |
| Necesidad | Reportar aviso, informe preliminar e informe final dentro de plazos legales estrictos |
| Producto | Web API + frontend web con ingesta automática, SLA, hitos, historial y notificaciones |
| Beneficio | Menor riesgo de sanción y evidencia auditable del cumplimiento normativo |
| Diferenciador | Integración webhook con INVGATE, plazos calculados desde la toma de conocimiento y outbox con idempotencia |

## Principios de producto

1. La trazabilidad es más importante que la conveniencia: cada acción queda registrada.
2. Los plazos se calculan una vez y se conservan como snapshot.
3. La notificación se reserva solo cuando el envío fue exitoso o queda pendiente con reintento.
4. El acceso se concede por transacción, no solo por rol textual.
5. La configuración externa reemplaza a los secretos embebidos.

## Métricas de éxito

| Métrica | Meta |
| --- | --- |
| Tiempo desde webhook hasta incidente persistido | < 1 minuto |
| Incidentes con snapshot SLA completo | 100% |
| Hitos registrados por incidente gestionado | 3 |
| Intentos de notificación con auditoría | 100% |
| Endpoints protegidos con `401`/`403` correctos | 100% en plan de pruebas |
| Bootstrap inicial con contraseña factory | 0 (no existe) |

## Evolución prevista

- Fase actual: trazabilidad y notificación del flujo principal.
- Pendiente: credenciales reales INVGATE/Graph, validación del perfil de ciclo de incidentes con Key User y hardening de producción.
- Fuera de alcance: demo móvil, deduplicación de tickets, falsos positivos y canales adicionales.
