-- ============================================================================
-- Script: 05_sp_post_load_stamp.sql
-- Description: Bronze post-load stored procedure. Stamps _loaded_at and
--              _source_file on newly loaded rows (WHERE _loaded_at IS NULL).
--              Watermark completion (marking the load as COMPLETED with row
--              counts) is handled by dbo.sp_complete_load in steel_control_db,
--              called by a separate pipeline activity.
--
-- Layer: Bronze (Raw)
-- ============================================================================

CREATE OR ALTER PROCEDURE bronze.sp_post_load
    @table_name  VARCHAR(200),
    @source_file VARCHAR(500)
AS
BEGIN
    SET NOCOUNT ON;

    -- Stamp _loaded_at and _source_file on newly loaded rows
    DECLARE @sql NVARCHAR(MAX);
    SET @sql = 'UPDATE ' + QUOTENAME(PARSENAME(@table_name, 2))
             + '.' + QUOTENAME(PARSENAME(@table_name, 1))
             + ' SET _loaded_at = GETDATE(), _source_file = @src'
             + ' WHERE _loaded_at IS NULL;';
    EXEC sp_executesql @sql, N'@src VARCHAR(500)', @src = @source_file;

    PRINT 'Post-load complete for ' + @table_name;
END;
GO
