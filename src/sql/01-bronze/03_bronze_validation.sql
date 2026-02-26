-- ============================================================================
-- Script: 03_bronze_validation.sql
-- Description: Validation queries for Bronze layer data quality checks
-- Layer: Bronze (Raw)
-- Usage: Run each section individually to inspect Bronze data after loading
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Row counts for all Bronze tables
-- ---------------------------------------------------------------------------
SELECT 'raw_production_runs'    AS table_name, COUNT(*) AS row_count FROM bronze.raw_production_runs
UNION ALL
SELECT 'raw_quality_inspections',              COUNT(*)              FROM bronze.raw_quality_inspections
UNION ALL
SELECT 'raw_equipment_sensors',                COUNT(*)              FROM bronze.raw_equipment_sensors
UNION ALL
SELECT 'raw_material_inventory',               COUNT(*)              FROM bronze.raw_material_inventory
UNION ALL
SELECT 'raw_defect_records',                   COUNT(*)              FROM bronze.raw_defect_records
UNION ALL
SELECT 'raw_production_orders',                COUNT(*)              FROM bronze.raw_production_orders
ORDER BY table_name;
GO

-- ---------------------------------------------------------------------------
-- 2. Sample rows from each table (first 5)
-- ---------------------------------------------------------------------------
SELECT TOP 5 * FROM bronze.raw_production_runs;
GO
SELECT TOP 5 * FROM bronze.raw_quality_inspections;
GO
SELECT TOP 5 * FROM bronze.raw_equipment_sensors;
GO
SELECT TOP 5 * FROM bronze.raw_material_inventory;
GO
SELECT TOP 5 * FROM bronze.raw_defect_records;
GO
SELECT TOP 5 * FROM bronze.raw_production_orders;
GO

-- ---------------------------------------------------------------------------
-- 3. Check for NULL _loaded_at values (should be zero if defaults worked)
-- ---------------------------------------------------------------------------
SELECT 'raw_production_runs'    AS table_name, COUNT(*) AS null_loaded_at FROM bronze.raw_production_runs    WHERE _loaded_at IS NULL
UNION ALL
SELECT 'raw_quality_inspections',              COUNT(*)                   FROM bronze.raw_quality_inspections WHERE _loaded_at IS NULL
UNION ALL
SELECT 'raw_equipment_sensors',                COUNT(*)                   FROM bronze.raw_equipment_sensors   WHERE _loaded_at IS NULL
UNION ALL
SELECT 'raw_material_inventory',               COUNT(*)                   FROM bronze.raw_material_inventory  WHERE _loaded_at IS NULL
UNION ALL
SELECT 'raw_defect_records',                   COUNT(*)                   FROM bronze.raw_defect_records      WHERE _loaded_at IS NULL
UNION ALL
SELECT 'raw_production_orders',                COUNT(*)                   FROM bronze.raw_production_orders   WHERE _loaded_at IS NULL
ORDER BY table_name;
GO

-- ---------------------------------------------------------------------------
-- 4. Distinct values in key categorical columns
-- ---------------------------------------------------------------------------

-- Steel grades used across production runs
SELECT DISTINCT steel_grade
FROM bronze.raw_production_runs
ORDER BY steel_grade;
GO

-- Shifts
SELECT DISTINCT shift
FROM bronze.raw_production_runs
ORDER BY shift;
GO

-- Quality inspection test types
SELECT DISTINCT test_type
FROM bronze.raw_quality_inspections
ORDER BY test_type;
GO

-- Quality inspection results
SELECT DISTINCT result
FROM bronze.raw_quality_inspections
ORDER BY result;
GO

-- Equipment sensor statuses
SELECT DISTINCT status
FROM bronze.raw_equipment_sensors
ORDER BY status;
GO

-- Material types
SELECT DISTINCT material_type
FROM bronze.raw_material_inventory
ORDER BY material_type;
GO

-- Material grades
SELECT DISTINCT grade
FROM bronze.raw_material_inventory
ORDER BY grade;
GO

-- Defect types
SELECT DISTINCT defect_type
FROM bronze.raw_defect_records
ORDER BY defect_type;
GO

-- Defect severities
SELECT DISTINCT severity
FROM bronze.raw_defect_records
ORDER BY severity;
GO

-- Order priorities
SELECT DISTINCT priority
FROM bronze.raw_production_orders
ORDER BY priority;
GO

-- Order statuses
SELECT DISTINCT status
FROM bronze.raw_production_orders
ORDER BY status;
GO

-- ---------------------------------------------------------------------------
-- 5. Bronze load history (from watermark table)
-- ---------------------------------------------------------------------------
-- Shows all Bronze load events, most recent first
SELECT
    watermark_id,
    table_name,
    source_file,
    load_status,
    rows_inserted,
    load_started_at,
    load_completed_at
FROM [steel_control_db].dbo.load_watermark
WHERE layer = 'BRONZE'
ORDER BY load_started_at DESC;
GO

-- ---------------------------------------------------------------------------
-- 6. Orphaned loads (started but never completed)
-- ---------------------------------------------------------------------------
-- If any rows appear here, the post-load SP did not finish.
-- This may indicate a pipeline failure between the Copy Data and
-- Post_Load activities inside the ForEach loop.
SELECT
    watermark_id,
    table_name,
    source_file,
    load_status,
    load_started_at
FROM [steel_control_db].dbo.load_watermark
WHERE layer = 'BRONZE'
  AND load_status IN ('STARTED', 'FAILED')
ORDER BY load_started_at DESC;
GO

-- ---------------------------------------------------------------------------
-- 7. Latest load summary
-- ---------------------------------------------------------------------------
-- Shows the most recent completed load per table with row counts
SELECT
    w.table_name,
    w.rows_inserted,
    w.load_started_at,
    w.load_completed_at,
    DATEDIFF(SECOND, w.load_started_at, w.load_completed_at) AS duration_seconds
FROM [steel_control_db].dbo.load_watermark w
INNER JOIN (
    SELECT table_name, MAX(watermark_id) AS max_id
    FROM [steel_control_db].dbo.load_watermark
    WHERE layer = 'BRONZE'
      AND load_status = 'COMPLETED'
    GROUP BY table_name
) latest ON w.watermark_id = latest.max_id
ORDER BY w.table_name;
GO
