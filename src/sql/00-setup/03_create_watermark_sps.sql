-- ============================================================================
-- Script: 03_create_watermark_sps.sql
-- Description: Stored procedures for watermark operations. These SPs live in
--              the SQL Database (steel_control_db) because Fabric Warehouse
--              does not support cross-database DML. Pipeline activities call
--              these SPs via a connection to steel_control_db.
--
-- Layer: Setup
-- Target: SQL Database (steel_control_db)
-- ============================================================================

-- ---------------------------------------------------------------------------
-- sp_start_load: Called BEFORE a table load begins.
-- Marks any stuck STARTED rows as FAILED, then inserts a new STARTED row.
-- Used by Bronze pre-load pipeline activities.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_start_load
    @layer       VARCHAR(50),
    @table_name  VARCHAR(200),
    @source_file VARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- Mark any stuck STARTED rows as FAILED
    UPDATE dbo.load_watermark
    SET load_status = 'FAILED', load_completed_at = GETDATE()
    WHERE layer = @layer
      AND table_name = @table_name
      AND load_status = 'STARTED';

    -- Insert a new STARTED watermark row
    INSERT INTO dbo.load_watermark
        (layer, table_name, source_file, load_status, load_started_at)
    VALUES (@layer, @table_name, @source_file, 'STARTED', GETDATE());
END;
GO

-- ---------------------------------------------------------------------------
-- sp_complete_load: Called AFTER a table load succeeds.
-- Updates the STARTED watermark row to COMPLETED with row counts.
-- Used by Bronze post-load and Silver/Gold pipeline activities.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_complete_load
    @table_name    VARCHAR(200),
    @rows_inserted INT = 0,
    @rows_updated  INT = 0
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE dbo.load_watermark
    SET load_status       = 'COMPLETED',
        rows_inserted     = @rows_inserted,
        rows_updated      = @rows_updated,
        load_completed_at = GETDATE()
    WHERE table_name = @table_name
      AND load_status = 'STARTED';
END;
GO

-- ---------------------------------------------------------------------------
-- sp_log_load: Single-step logging for Silver and Gold layers.
-- Inserts a COMPLETED watermark row in one call (no STARTED phase).
-- Used by Silver/Gold pipeline Script activities.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_log_load
    @layer         VARCHAR(50),
    @table_name    VARCHAR(200),
    @rows_inserted INT = 0,
    @rows_updated  INT = 0
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.load_watermark
        (layer, table_name, load_status, rows_inserted, rows_updated,
         load_started_at, load_completed_at)
    VALUES (@layer, @table_name, 'COMPLETED', @rows_inserted, @rows_updated,
            GETDATE(), GETDATE());
END;
GO
