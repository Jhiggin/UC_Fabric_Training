-- ============================================================================
-- Script: 09_silver_validation.sql
-- Description: Validation queries for Silver layer data quality checks
-- Layer: Silver (Cleansed)
-- Usage: Run each section individually to verify Silver transformations
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. Row counts: Silver vs Bronze comparison
-- ---------------------------------------------------------------------------
SELECT
    'production_runs'       AS table_name,
    (SELECT COUNT(*) FROM bronze.raw_production_runs)    AS bronze_rows,
    (SELECT COUNT(*) FROM silver.production_runs)        AS silver_rows
UNION ALL
SELECT
    'quality_inspections',
    (SELECT COUNT(*) FROM bronze.raw_quality_inspections),
    (SELECT COUNT(*) FROM silver.quality_inspections)
UNION ALL
SELECT
    'equipment_readings',
    (SELECT COUNT(*) FROM bronze.raw_equipment_sensors),
    (SELECT COUNT(*) FROM silver.equipment_readings)
UNION ALL
SELECT
    'material_inventory',
    (SELECT COUNT(*) FROM bronze.raw_material_inventory),
    (SELECT COUNT(*) FROM silver.material_inventory)
UNION ALL
SELECT
    'defect_records',
    (SELECT COUNT(*) FROM bronze.raw_defect_records),
    (SELECT COUNT(*) FROM silver.defect_records)
UNION ALL
SELECT
    'production_orders',
    (SELECT COUNT(*) FROM bronze.raw_production_orders),
    (SELECT COUNT(*) FROM silver.production_orders)
ORDER BY table_name;
GO

-- ---------------------------------------------------------------------------
-- 2. Check for NULLs in NOT NULL columns
-- ---------------------------------------------------------------------------
SELECT 'production_runs' AS table_name, 'heat_id' AS column_name,
    COUNT(*) AS null_count FROM silver.production_runs WHERE heat_id IS NULL
UNION ALL
SELECT 'production_runs', 'start_time',
    COUNT(*) FROM silver.production_runs WHERE start_time IS NULL
UNION ALL
SELECT 'production_runs', 'steel_grade',
    COUNT(*) FROM silver.production_runs WHERE steel_grade IS NULL
UNION ALL
SELECT 'quality_inspections', 'inspection_id',
    COUNT(*) FROM silver.quality_inspections WHERE inspection_id IS NULL
UNION ALL
SELECT 'quality_inspections', 'heat_id',
    COUNT(*) FROM silver.quality_inspections WHERE heat_id IS NULL
UNION ALL
SELECT 'equipment_readings', 'sensor_id',
    COUNT(*) FROM silver.equipment_readings WHERE sensor_id IS NULL
UNION ALL
SELECT 'equipment_readings', 'reading_time',
    COUNT(*) FROM silver.equipment_readings WHERE reading_time IS NULL
UNION ALL
SELECT 'material_inventory', 'material_id',
    COUNT(*) FROM silver.material_inventory WHERE material_id IS NULL
UNION ALL
SELECT 'defect_records', 'defect_id',
    COUNT(*) FROM silver.defect_records WHERE defect_id IS NULL
UNION ALL
SELECT 'production_orders', 'order_id',
    COUNT(*) FROM silver.production_orders WHERE order_id IS NULL
ORDER BY table_name, column_name;
GO

-- ---------------------------------------------------------------------------
-- 3. Validity distribution (_is_valid = 1 vs 0) per table
-- ---------------------------------------------------------------------------
SELECT 'production_runs' AS table_name, _is_valid, COUNT(*) AS row_count
FROM silver.production_runs GROUP BY _is_valid
UNION ALL
SELECT 'quality_inspections', _is_valid, COUNT(*)
FROM silver.quality_inspections GROUP BY _is_valid
UNION ALL
SELECT 'equipment_readings', _is_valid, COUNT(*)
FROM silver.equipment_readings GROUP BY _is_valid
UNION ALL
SELECT 'material_inventory', _is_valid, COUNT(*)
FROM silver.material_inventory GROUP BY _is_valid
UNION ALL
SELECT 'defect_records', _is_valid, COUNT(*)
FROM silver.defect_records GROUP BY _is_valid
UNION ALL
SELECT 'production_orders', _is_valid, COUNT(*)
FROM silver.production_orders GROUP BY _is_valid
ORDER BY table_name, _is_valid;
GO

-- ---------------------------------------------------------------------------
-- 4. Dedup effectiveness: equipment_readings should have fewer rows than bronze
-- ---------------------------------------------------------------------------
SELECT
    (SELECT COUNT(*) FROM bronze.raw_equipment_sensors) AS bronze_sensor_rows,
    (SELECT COUNT(*) FROM silver.equipment_readings)    AS silver_reading_rows,
    (SELECT COUNT(*) FROM bronze.raw_equipment_sensors)
        - (SELECT COUNT(*) FROM silver.equipment_readings) AS duplicates_removed;
GO

-- ---------------------------------------------------------------------------
-- 5. Sample invalid rows for inspection
-- ---------------------------------------------------------------------------
SELECT TOP 10 *, 'production_runs' AS source_table
FROM silver.production_runs WHERE _is_valid = 0;
GO

SELECT TOP 10 *, 'quality_inspections' AS source_table
FROM silver.quality_inspections WHERE _is_valid = 0;
GO

SELECT TOP 10 *, 'equipment_readings' AS source_table
FROM silver.equipment_readings WHERE _is_valid = 0;
GO

SELECT TOP 10 *, 'material_inventory' AS source_table
FROM silver.material_inventory WHERE _is_valid = 0;
GO

SELECT TOP 10 *, 'defect_records' AS source_table
FROM silver.defect_records WHERE _is_valid = 0;
GO

SELECT TOP 10 *, 'production_orders' AS source_table
FROM silver.production_orders WHERE _is_valid = 0;
GO

-- ---------------------------------------------------------------------------
-- 6. Verify standardized casing (all values should be UPPER)
-- ---------------------------------------------------------------------------
-- Any rows here indicate casing was NOT standardized properly
SELECT 'production_runs.steel_grade' AS field, steel_grade AS value
FROM silver.production_runs
WHERE steel_grade <> UPPER(steel_grade) COLLATE Latin1_General_BIN
UNION ALL
SELECT 'production_runs.shift', shift
FROM silver.production_runs
WHERE shift <> UPPER(shift) COLLATE Latin1_General_BIN
UNION ALL
SELECT 'quality_inspections.result', result
FROM silver.quality_inspections
WHERE result <> UPPER(result) COLLATE Latin1_General_BIN
UNION ALL
SELECT 'equipment_readings.status', status
FROM silver.equipment_readings
WHERE status <> UPPER(status) COLLATE Latin1_General_BIN
UNION ALL
SELECT 'production_orders.priority', priority
FROM silver.production_orders
WHERE priority <> UPPER(priority) COLLATE Latin1_General_BIN;
GO

-- ---------------------------------------------------------------------------
-- 7. Cross-reference: heat_ids in quality_inspections should exist
--    in production_runs (orphan check after transform)
-- ---------------------------------------------------------------------------
SELECT qi.heat_id, COUNT(*) AS orphan_inspection_count
FROM silver.quality_inspections qi
LEFT JOIN silver.production_runs pr ON qi.heat_id = pr.heat_id
WHERE pr.heat_id IS NULL
GROUP BY qi.heat_id
ORDER BY orphan_inspection_count DESC;
GO

-- Cross-reference: heat_ids in defect_records
SELECT dr.heat_id, COUNT(*) AS orphan_defect_count
FROM silver.defect_records dr
LEFT JOIN silver.production_runs pr ON dr.heat_id = pr.heat_id
WHERE pr.heat_id IS NULL
GROUP BY dr.heat_id
ORDER BY orphan_defect_count DESC;
GO
