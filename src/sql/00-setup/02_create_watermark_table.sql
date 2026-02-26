-- ============================================================================
-- Script: 02_create_watermark_table.sql
-- Description: Create the load_watermark control table for tracking ingestion
--              status across all medallion layers
-- Layer: Setup
-- Target: SQL Database (steel_control_db) — NOT the Fabric Warehouse.
--         This table lives in the control database so that pipeline SPs in
--         the warehouse can reference it via three-part naming:
--         [steel_control_db].dbo.load_watermark
-- ============================================================================

DROP TABLE IF EXISTS dbo.load_watermark;
GO

CREATE TABLE dbo.load_watermark (
    watermark_id        BIGINT IDENTITY,
    layer               VARCHAR(10)   NOT NULL,
    table_name          VARCHAR(200)  NOT NULL,
    source_file         VARCHAR(500)  NULL,
    load_status         VARCHAR(20)   NOT NULL,
    rows_inserted       INT           NULL,
    rows_updated        INT           NULL,
    load_started_at     DATETIME2(6)  NOT NULL,
    load_completed_at   DATETIME2(6)  NULL
);
GO
