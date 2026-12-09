SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @IdUsuario BIGINT = 1;
    DECLARE @NombreUsuario VARCHAR(50) = 'admin';
    DECLARE @HashPlaceholder VARCHAR(255) = 'HASH_PLACEHOLDER_CAMBIAR_EN_PROD';
    DECLARE @PrefijoHashSemilla VARCHAR(50) = '0pYh9z7T';

    DELETE ur
    FROM dbo.TbSitracUsuarioRol ur
    WHERE ur.IdUsuario = @IdUsuario
      AND EXISTS (
          SELECT 1
          FROM dbo.TbSitracUsuario u
          WHERE u.IdUsuario = @IdUsuario
            AND u.NombreUsuario = @NombreUsuario
            AND u.AuditNotDeleted = 1
            AND (
                u.PasswordHash = @HashPlaceholder
                OR (u.PasswordHash LIKE @PrefijoHashSemilla + '%' AND LEN(u.PasswordHash) IN (44, 56))
            )
      );

    DELETE u
    FROM dbo.TbSitracUsuario u
    WHERE u.IdUsuario = @IdUsuario
      AND u.NombreUsuario = @NombreUsuario
      AND u.AuditNotDeleted = 1
      AND (
          u.PasswordHash = @HashPlaceholder
          OR (u.PasswordHash LIKE @PrefijoHashSemilla + '%' AND LEN(u.PasswordHash) IN (44, 56))
      );

    COMMIT TRANSACTION;
    PRINT '>> Migración V0012 aplicada: corrección de limpieza del usuario semilla inválido.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO
