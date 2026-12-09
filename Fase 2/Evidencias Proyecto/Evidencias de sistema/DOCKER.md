# Docker — SITRAC-ANCI

## 1. Servicios

| Servicio | Imagen/base | Puerto host | Función |
| --- | --- | --- | --- |
| `sqlserver` (contenedor `sitrac_sqlserver`) | SQL Server 2022 | `1433` | Base `DbSitrac` |
| `sitrac-api` (contenedor `sitrac_api`) | `Sitrac.dockerfile`, multi-stage, usuario no-root | `5117` | API REST y migraciones Evolve |

Los nombres de servicio usados en los comandos son `sqlserver` y `sitrac-api`.

## 2. Requisitos

- Docker Engine y Docker Compose v2.
- Puertos `1433`, `5117` y `5500` disponibles.
- Copia local de `.env` con valores reales; nunca versionar secretos.

## 3. Configuración inicial

```bash
cp .env.example .env
# editar .env y reemplazar todos los marcadores CAMBIAR_*
docker compose config
```

Variables críticas:

```text
MSSQL_SA_PASSWORD=<secreto>
SITRAC_DB_PASSWORD=<mismo secreto>
JwtSettings__SecretKey=<secreto de al menos 32 caracteres>
WebhookApiKey=<secreto>
Seguridad__HabilitarBootstrap=true
ASPNETCORE_ENVIRONMENT=Development
```

`GraphConfig__*` se deja vacío o con marcadores mientras no haya credenciales reales; `ConfiguracionGraph.EstaConfigurado()` evita envíos con datos falsos. `TeamsConfig__Enabled=false` es el valor por defecto.

## 4. Arranque

```bash
docker compose up --build -d
docker compose ps
docker compose logs -f sitrac-api
```

Espere a que `sitrac-sqlserver` esté `healthy`. La API aplica Evolve `V0001`–`V0012` al arrancar desde `/Sitrac.MigracionBd/Scripts`. No cambiar el `WORKDIR /app`: `Program.cs` resuelve esa ruta relativa.

Verificación rápida:

```bash
curl -i http://127.0.0.1:5117/swagger/index.html
```

`200` con `Development`; `404` con `Production`.

## 5. Acceso inicial con V0012

Después del arranque, verificar que el usuario semilla inválido de V0007/V0011 fue eliminado:

```sql
USE DbSitrac;
GO

SELECT u.IdUsuario, u.NombreUsuario, u.PasswordHash, ur.IdUsuarioRol
FROM TbSitracUsuario u
LEFT JOIN TbSitracUsuarioRol ur
  ON ur.IdUsuario = u.IdUsuario AND ur.AuditNotDeleted = 1
WHERE u.IdUsuario = 1 AND u.NombreUsuario = 'admin';
GO
```

Resultado esperado: `0 filas`. V0012 corrige el error de V0011, que comparaba hashes con longitudes distintas. No usar `admin` ni `Admin123!`: no hay contraseña factory operativa.

Bootstrap una sola vez con credenciales definidas por TI:

```bash
curl -i -X POST 'http://127.0.0.1:5117/api/Auth/bootstrap' \
  -H 'Content-Type: application/json' \
  -d '{"username":"<USUARIO_BOOTSTRAP>","password":"<PASSWORD_BOOTSTRAP>","nombreCompleto":"Administrador inicial"}'
```

Resultados: `200` la primera vez, `409` si ya existe un administrador real de un bootstrap anterior, `403` si el flag está apagado.

Luego bloquear el endpoint:

```text
Seguridad__HabilitarBootstrap=false
```

```bash
docker compose up -d --force-recreate sitrac-api
curl -i -X POST 'http://127.0.0.1:5117/api/Auth/bootstrap' \
  -H 'Content-Type: application/json' \
  -d '{}'
```

Resultado esperado: `403`.

## 6. Reinicio local limpio

Solo en entorno descartable:

```bash
docker compose down -v
docker compose up --build -d
```

Después de reiniciar, repetir la verificación SQL, el bootstrap y el login.

## 7. Troubleshooting

| Síntoma | Acción |
| --- | --- |
| `docker compose: command not found` | Instalar Docker Desktop/Compose v2 |
| SQL Server no pasa healthcheck | Revisar `MSSQL_SA_PASSWORD` y esperar hasta 60 s |
| API no arranca por migraciones | Revisar logs y cadena `ConnectionStrings__SitracConnection` |
| `localhost` no conecta | Usar `127.0.0.1` para evitar IPv6 `::1` |
| Bootstrap `409` | Usar credenciales del administrador existente; no usar el seed |
| Correo no llega | Revisar `GraphConfig`, permiso `Mail.Send` y destinatarios activos |
