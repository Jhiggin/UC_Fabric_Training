-- ============================================================================
-- Script: 12_gold_validation.sql
-- Description: Validation queries for the Gold layer star schema
-- Layer: Gold (Curated)
-- Notes: Run after executing 11_execute_all_gold_loads.sql to verify data
--        integrity, referential completeness, and basic sanity checks.
-- ============================================================================

-- -------------------------------------------------------------------------
-- 1. Row counts for all Gold tables
-- -------------------------------------------------------------------------
PRINT '=== Table Row Counts ===';

SELECT 'dim_date'        AS table_name, COUNT(*) AS row_count FROM gold.dim_date
UNION ALL
SELECT 'dim_equipment',   COUNT(*) FROM gold.dim_equipment
UNION ALL
SELECT 'dim_steel_grade', COUNT(*) FROM gold.dim_steel_grade
UNION ALL
SELECT 'dim_customer',    COUNT(*) FROM gold.dim_customer
UNION ALL
SELECT 'dim_defect_type', COUNT(*) FROM gold.dim_defect_type
UNION ALL
SELECT 'fact_production', COUNT(*) FROM gold.fact_production
UNION ALL
SELECT 'fact_quality',    COUNT(*) FROM gold.fact_quality
UNION ALL
SELECT 'fact_defects',    COUNT(*) FROM gold.fact_defects
ORDER BY table_name;
GO

-- -------------------------------------------------------------------------
-- 2. Orphan foreign key checks (should return 0 rows each)
-- -------------------------------------------------------------------------
PRINT '=== Orphan FK Checks (expecting 0 rows) ===';

-- fact_production: orphan date keys
SELECT 'fact_production -> dim_date' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_production fp
LEFT JOIN gold.dim_date dd ON dd.date_key = fp.date_key
WHERE dd.date_key IS NULL;

-- fact_production: orphan equipment keys
SELECT 'fact_production -> dim_equipment' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_production fp
LEFT JOIN gold.dim_equipment de ON de.equipment_key = fp.equipment_key
WHERE de.equipment_key IS NULL;

-- fact_production: orphan steel grade keys
SELECT 'fact_production -> dim_steel_grade' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_production fp
LEFT JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key
WHERE dsg.steel_grade_key IS NULL;

-- fact_quality: orphan date keys
SELECT 'fact_quality -> dim_date' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_quality fq
LEFT JOIN gold.dim_date dd ON dd.date_key = fq.date_key
WHERE dd.date_key IS NULL;

-- fact_quality: orphan steel grade keys
SELECT 'fact_quality -> dim_steel_grade' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_quality fq
LEFT JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fq.steel_grade_key
WHERE dsg.steel_grade_key IS NULL;

-- fact_defects: orphan date keys
SELECT 'fact_defects -> dim_date' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_defects fd
LEFT JOIN gold.dim_date dd ON dd.date_key = fd.date_key
WHERE dd.date_key IS NULL;

-- fact_defects: orphan steel grade keys
SELECT 'fact_defects -> dim_steel_grade' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_defects fd
LEFT JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fd.steel_grade_key
WHERE dsg.steel_grade_key IS NULL;

-- fact_defects: orphan defect type keys
SELECT 'fact_defects -> dim_defect_type' AS fk_check, COUNT(*) AS orphan_count
FROM gold.fact_defects fd
LEFT JOIN gold.dim_defect_type ddt ON ddt.defect_type_key = fd.defect_type_key
WHERE ddt.defect_type_key IS NULL;
GO

-- -------------------------------------------------------------------------
-- 3. Dimension cardinality checks
-- -------------------------------------------------------------------------
PRINT '=== Dimension Cardinality ===';

SELECT 'dim_date: distinct years' AS check_name,
    COUNT(DISTINCT year) AS distinct_count
FROM gold.dim_date WHERE date_key > 0;

SELECT 'dim_equipment: by category' AS check_name,
    equipment_category, COUNT(*) AS count
FROM gold.dim_equipment
WHERE equipment_key > 0
GROUP BY equipment_category;

SELECT 'dim_steel_grade: by category' AS check_name,
    grade_category, COUNT(*) AS count
FROM gold.dim_steel_grade
WHERE steel_grade_key > 0
GROUP BY grade_category;

SELECT 'dim_defect_type: by category' AS check_name,
    defect_category, COUNT(*) AS count
FROM gold.dim_defect_type
WHERE defect_type_key > 0
GROUP BY defect_category;
GO

-- -------------------------------------------------------------------------
-- 4. Fact table aggregation sanity checks
-- -------------------------------------------------------------------------
PRINT '=== Fact Aggregation Sanity Checks ===';

SELECT
    'fact_production' AS table_name,
    COUNT(*)                           AS total_rows,
    SUM(batch_weight_tons)             AS total_weight_tons,
    AVG(actual_temp_celsius)           AS avg_temperature,
    AVG(duration_minutes)              AS avg_duration_min,
    SUM(energy_kwh)                    AS total_energy_kwh,
    AVG(scrap_percentage)              AS avg_scrap_pct
FROM gold.fact_production;

SELECT
    'fact_quality' AS table_name,
    COUNT(*)                           AS total_rows,
    SUM(CAST(is_pass AS INT))          AS total_pass,
    COUNT(*) - SUM(CAST(is_pass AS INT)) AS total_fail,
    CAST(SUM(CAST(is_pass AS INT)) AS DECIMAL(5,2))
        / NULLIF(COUNT(*), 0) * 100    AS pass_rate_pct
FROM gold.fact_quality;

SELECT
    'fact_defects' AS table_name,
    COUNT(*)                           AS total_rows,
    COUNT(DISTINCT heat_id)            AS distinct_heats,
    COUNT(DISTINCT defect_type_key)    AS distinct_defect_types
FROM gold.fact_defects;
GO

-- -------------------------------------------------------------------------
-- 5. Unknown member usage (key = -1)
-- -------------------------------------------------------------------------
PRINT '=== Unknown Member Usage (key = -1) ===';

SELECT 'fact_production: unknown date_key'        AS check_name, COUNT(*) AS count
FROM gold.fact_production WHERE date_key = -1
UNION ALL
SELECT 'fact_production: unknown equipment_key',   COUNT(*)
FROM gold.fact_production WHERE equipment_key = -1
UNION ALL
SELECT 'fact_production: unknown steel_grade_key', COUNT(*)
FROM gold.fact_production WHERE steel_grade_key = -1
UNION ALL
SELECT 'fact_quality: unknown date_key',           COUNT(*)
FROM gold.fact_quality WHERE date_key = -1
UNION ALL
SELECT 'fact_quality: unknown steel_grade_key',    COUNT(*)
FROM gold.fact_quality WHERE steel_grade_key = -1
UNION ALL
SELECT 'fact_defects: unknown date_key',           COUNT(*)
FROM gold.fact_defects WHERE date_key = -1
UNION ALL
SELECT 'fact_defects: unknown steel_grade_key',    COUNT(*)
FROM gold.fact_defects WHERE steel_grade_key = -1
UNION ALL
SELECT 'fact_defects: unknown defect_type_key',    COUNT(*)
FROM gold.fact_defects WHERE defect_type_key = -1;
GO

-- -------------------------------------------------------------------------
-- 6. Sample rows from each fact table with dimension lookups
-- -------------------------------------------------------------------------
PRINT '=== Sample Rows: fact_production (top 5) ===';

SELECT TOP 5
    fp.heat_id,
    dd.full_date,
    de.equipment_id,
    de.equipment_type,
    dsg.steel_grade,
    dsg.grade_family,
    fp.duration_minutes,
    fp.actual_temp_celsius,
    fp.batch_weight_tons,
    fp.energy_per_ton
FROM gold.fact_production fp
JOIN gold.dim_date dd           ON dd.date_key = fp.date_key
JOIN gold.dim_equipment de      ON de.equipment_key = fp.equipment_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fp.steel_grade_key
ORDER BY fp.production_key;
GO

PRINT '=== Sample Rows: fact_quality (top 5) ===';

SELECT TOP 5
    fq.inspection_id,
    dd.full_date,
    dsg.steel_grade,
    fq.test_type,
    fq.measurement,
    fq.target_value,
    fq.measurement_variance,
    fq.result,
    fq.is_pass
FROM gold.fact_quality fq
JOIN gold.dim_date dd           ON dd.date_key = fq.date_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fq.steel_grade_key
ORDER BY fq.quality_key;
GO

PRINT '=== Sample Rows: fact_defects (top 5) ===';

SELECT TOP 5
    fd.defect_id,
    dd.full_date,
    dsg.steel_grade,
    ddt.defect_type,
    ddt.defect_category,
    fd.severity,
    fd.severity_rank,
    fd.location
FROM gold.fact_defects fd
JOIN gold.dim_date dd           ON dd.date_key = fd.date_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fd.steel_grade_key
JOIN gold.dim_defect_type ddt   ON ddt.defect_type_key = fd.defect_type_key
ORDER BY fd.defect_key;
GO
