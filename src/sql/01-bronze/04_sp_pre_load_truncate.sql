-- ============================================================================
-- Script: 04_sp_pre_load_truncate.sql
-- Description: Bronze pre-load stored procedure. Cleans up orphaned rows
--              (WHERE _loaded_at IS NULL) left behind by a previously failed
--              load. Watermark operations (mark stuck rows FAILED, insert
--              STARTED row) are handled by dbo.sp_start_load in
--              steel_control_db, called by a separate pipeline activity.
--
-- Layer: Bronze (Raw)
-- ============================================================================

CREATE OR ALTER PROCEDURE bronze.sp_pre_load
    @table_name  VARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    -- Clean up orphaned rows from a previously failed load
    DECLARE @sql NVARCHAR(MAX);
    SET @sql = 'DELETE FROM ' + QUOTENAME(PARSENAME(@table_name, 2))
             + '.' + QUOTENAME(PARSENAME(@table_name, 1))
             + ' WHERE _loaded_at IS NULL;';
    EXEC sp_executesql @sql;

    PRINT 'Pre-load complete for ' + @table_name;
END;
GO
