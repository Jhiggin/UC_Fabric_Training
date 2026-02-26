# Module 9: Validation and Testing

## What You'll Learn

- Why validation is critical at every layer
- How to verify Bronze, Silver, and Gold data quality
- How to run cross-layer reconciliation queries
- How to build a validation checklist for production use

---

## Why Data Validation Matters

A data warehouse is only as trustworthy as the data it contains. Without validation:

- Incorrect aggregations lead to bad business decisions
- Missing rows create incomplete reports
- Type conversion failures silently drop data
- Orphan keys produce misleading join results

Validation should happen **at every layer** of the medallion architecture, not just at the end.

---

## Bronze Layer Validation

Bronze validation confirms that data arrived from source files intact.

### 1. Row Count Verification

Compare row counts against expected values from the data generator:

```sql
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
```

Expected (full data set):

| Table | Expected Rows |
|-------|--------------|
| raw_production_runs | 2,000 |
| raw_quality_inspections | 8,000 |
| raw_equipment_sensors | 50,000 |
| raw_material_inventory | 500 |
| raw_defect_records | 1,200 |
| raw_production_orders | 300 |

### 2. Metadata Column Check

Verify that `_loaded_at` is populated (not NULL):

```sql
SELECT
    'raw_production_runs' AS table_name,
    COUNT(*) AS total,
    SUM(CASE WHEN _loaded_at IS NULL THEN 1 ELSE 0 END) AS null_loaded_at
FROM bronze.raw_production_runs;
```

`null_loaded_at` should be 0.

### 3. Sample Inspection

Spot-check a few rows to confirm data looks correct:

```sql
SELECT TOP 5 * FROM bronze.raw_production_runs;
```

Look for: data in all columns, recognizable values (valid heat IDs, furnace IDs, etc.), and the expected quality issues (mixed dates, case variations).

### 4. Distinct Value Counts

Check that key categorical columns have expected variety:

```sql
SELECT COUNT(DISTINCT steel_grade) AS distinct_grades FROM bronze.raw_production_runs;
-- Expected: ~10+ (including case variants like 304L, 304l)

SELECT COUNT(DISTINCT defect_type) AS distinct_types FROM bronze.raw_defect_records;
-- Expected: ~8+ (including case variants)
```

---

## Silver Layer Validation

Silver validation confirms that transformations worked correctly.

### 1. Row Count Comparison

```sql
SELECT
    'production_runs' AS entity,
    (SELECT COUNT(*) FROM bronze.raw_production_runs) AS bronze_count,
    (SELECT COUNT(*) FROM silver.production_runs) AS silver_count

UNION ALL
SELECT
    'equipment_sensors/readings',
    (SELECT COUNT(*) FROM bronze.raw_equipment_sensors),
    (SELECT COUNT(*) FROM silver.equipment_readings)

UNION ALL
SELECT
    'quality_inspections',
    (SELECT COUNT(*) FROM bronze.raw_quality_inspections),
    (SELECT COUNT(*) FROM silver.quality_inspections)

UNION ALL
SELECT
    'defect_records',
    (SELECT COUNT(*) FROM bronze.raw_defect_records),
    (SELECT COUNT(*) FROM silver.defect_records)

UNION ALL
SELECT
    'material_inventory',
    (SELECT COUNT(*) FROM bronze.raw_material_inventory),
    (SELECT COUNT(*) FROM silver.material_inventory);
```

Expected behavior:
- **production_runs**: Silver count = Bronze count (all rows kept, some flagged invalid)
- **equipment_readings**: Silver count <= Bronze count (duplicates removed by `ROW_NUMBER()`)
- **Others**: Silver count = Bronze count (all rows kept)

### 2. Casing Standardization

```sql
-- Bronze has mixed case
SELECT DISTINCT steel_grade FROM bronze.raw_production_runs ORDER BY steel_grade;
-- Should show: 304L, 304l, a36, A36, etc.

-- Silver should be all uppercase
SELECT DISTINCT steel_grade FROM silver.production_runs ORDER BY steel_grade;
-- Should show: 1018, 17-4PH, 2205, 304L, 316L, 410, 420, 430, 4140, A36
```

### 3. Invalid Row Summary

```sql
SELECT
    'production_runs'      AS table_name,
    SUM(CASE WHEN _is_valid = 1 THEN 1 ELSE 0 END) AS valid_rows,
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) AS invalid_rows,
    COUNT(*) AS total_rows,
    CAST(100.0 * SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS invalid_pct
FROM silver.production_runs

UNION ALL

SELECT 'quality_inspections',
    SUM(CASE WHEN _is_valid = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*),
    CAST(100.0 * SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2))
FROM silver.quality_inspections

UNION ALL

SELECT 'equipment_readings',
    SUM(CASE WHEN _is_valid = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*),
    CAST(100.0 * SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2))
FROM silver.equipment_readings

UNION ALL

SELECT 'defect_records',
    SUM(CASE WHEN _is_valid = 1 THEN 1 ELSE 0 END),
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*),
    CAST(100.0 * SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2))
FROM silver.defect_records;
```

Invalid percentages should be small (1-5%), matching the quality issue injection rates.

### 4. Derived Column Spot Check

```sql
SELECT TOP 5
    heat_id,
    start_time,
    end_time,
    duration_minutes,
    target_temp_celsius,
    actual_temp_celsius,
    temp_variance_celsius
FROM silver.production_runs
WHERE _is_valid = 1
ORDER BY start_time;
```

Verify:
- `duration_minutes` = difference in minutes between start and end
- `temp_variance_celsius` = actual - target

### 5. Deduplication Verification

```sql
-- Check that no duplicates remain in equipment_readings
SELECT sensor_id, reading_time, COUNT(*) AS cnt
FROM silver.equipment_readings
GROUP BY sensor_id, reading_time
HAVING COUNT(*) > 1;
```

This query should return **zero rows**.

---

## Gold Layer Validation

Gold validation confirms the star schema is correctly built.

### 1. Dimension Cardinality

```sql
SELECT 'dim_date'        AS dimension, COUNT(*) AS row_count FROM gold.dim_date
UNION ALL
SELECT 'dim_equipment',                COUNT(*)              FROM gold.dim_equipment
UNION ALL
SELECT 'dim_steel_grade',             COUNT(*)              FROM gold.dim_steel_grade
UNION ALL
SELECT 'dim_customer',                COUNT(*)              FROM gold.dim_customer
UNION ALL
SELECT 'dim_defect_type',             COUNT(*)              FROM gold.dim_defect_type
ORDER BY dimension;
```

### 2. Referential Integrity

Every foreign key in a fact table should resolve to an existing dimension key:

```sql
-- fact_production referential integrity
SELECT
    SUM(CASE WHEN dd.date_key IS NULL THEN 1 ELSE 0 END) AS orphan_dates,
    SUM(CASE WHEN de.equipment_key IS NULL THEN 1 ELSE 0 END) AS orphan_equipment,
    SUM(CASE WHEN dsg.steel_grade_key IS NULL THEN 1 ELSE 0 END) AS orphan_grades
FROM gold.fact_production fp
LEFT JOIN gold.dim_date dd ON dd.date_key = fp.date_key
LEFT JOIN gold.dim_equipment de ON de.equipment_key = fp.equipment_key
LEFT JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key;
```

All orphan counts should be **zero**.

### 3. Fact Aggregation Sanity

```sql
-- Production summary by steel grade
SELECT
    dsg.steel_grade,
    dsg.grade_family,
    COUNT(*) AS total_heats,
    AVG(fp.batch_weight_tons) AS avg_batch_weight,
    AVG(fp.energy_per_ton) AS avg_energy_per_ton
FROM gold.fact_production fp
JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key
WHERE dsg.steel_grade <> 'Unknown'
GROUP BY dsg.steel_grade, dsg.grade_family
ORDER BY total_heats DESC;
```

Review the results for reasonableness: are batch weights within expected ranges? Is energy per ton consistent?

### 4. Unknown Member Analysis

```sql
-- How many facts map to Unknown dimensions?
SELECT
    'fact_production' AS fact_table,
    SUM(CASE WHEN date_key = -1 THEN 1 ELSE 0 END) AS unknown_date,
    SUM(CASE WHEN equipment_key = -1 THEN 1 ELSE 0 END) AS unknown_equipment,
    SUM(CASE WHEN steel_grade_key = -1 THEN 1 ELSE 0 END) AS unknown_grade,
    COUNT(*) AS total
FROM gold.fact_production

UNION ALL

SELECT
    'fact_quality',
    SUM(CASE WHEN date_key = -1 THEN 1 ELSE 0 END),
    0,
    SUM(CASE WHEN steel_grade_key = -1 THEN 1 ELSE 0 END),
    COUNT(*)
FROM gold.fact_quality

UNION ALL

SELECT
    'fact_defects',
    SUM(CASE WHEN date_key = -1 THEN 1 ELSE 0 END),
    0,
    SUM(CASE WHEN steel_grade_key = -1 THEN 1 ELSE 0 END),
    COUNT(*)
FROM gold.fact_defects;
```

A small number of Unknown mappings is normal and reflects data where dimension attributes could not be resolved.

---

## Cross-Layer Reconciliation

These queries trace data across all three layers to ensure nothing was lost unexpectedly.

### Production Runs Reconciliation

```sql
SELECT
    (SELECT COUNT(*) FROM bronze.raw_production_runs) AS bronze_total,
    (SELECT COUNT(*) FROM silver.production_runs) AS silver_total,
    (SELECT COUNT(*) FROM silver.production_runs WHERE _is_valid = 1) AS silver_valid,
    (SELECT COUNT(*) FROM gold.fact_production) AS gold_total;
```

Expected relationship:
- `bronze_total` = `silver_total` (no rows dropped in Silver)
- `silver_valid` >= `gold_total` (Gold only loads valid rows)

### Quality Inspections Reconciliation

```sql
SELECT
    (SELECT COUNT(*) FROM bronze.raw_quality_inspections) AS bronze_total,
    (SELECT COUNT(*) FROM silver.quality_inspections) AS silver_total,
    (SELECT COUNT(*) FROM silver.quality_inspections WHERE _is_valid = 1) AS silver_valid,
    (SELECT COUNT(*) FROM gold.fact_quality) AS gold_total;
```

---

## Common Issues and Solutions

| Issue | Symptom | Resolution |
|-------|---------|------------|
| Gold row count much lower than Silver valid | Many dimension lookups failing | Check that dimension tables are populated before fact loads |
| High Unknown member counts | Dimension keys not resolving | Verify Silver data matches dimension source queries |
| Silver invalid percentage > 10% | More bad data than expected | Check Bronze for unexpected patterns; review validation rules |
| Cross-layer counts do not reconcile | Data lost between layers | Check stored procedure WHERE clauses and JOIN conditions |
| Deduplication removed too many rows | Partition key too broad | Review the `PARTITION BY` clause in the ROW_NUMBER() expression |

---

## Production Validation Checklist

For ongoing production use, run these checks after every pipeline execution:

- [ ] Bronze row counts match source file line counts (minus header)
- [ ] Bronze `_loaded_at` is populated for all rows
- [ ] Silver row counts reconcile with Bronze (accounting for deduplication)
- [ ] Silver invalid percentage is within expected range (< 5%)
- [ ] Silver derived columns are calculated correctly (spot check)
- [ ] Gold dimension counts are stable (same number of grades, equipment, etc.)
- [ ] Gold fact row counts reconcile with Silver valid rows
- [ ] Gold referential integrity check returns zero orphans
- [ ] Gold Unknown member counts are within acceptable limits
- [ ] Cross-layer reconciliation queries balance

---

## Summary

You validated data quality at every layer of the medallion architecture. Bronze validation confirms raw data arrived intact. Silver validation verifies transformations, deduplication, and the `_is_valid` flag. Gold validation checks star schema integrity, referential relationships, and Unknown member usage. Cross-layer reconciliation traces data from source to analytics, ensuring nothing was lost.

---

**Next Module:** [Module 10: Next Steps and Extensions](10-next-steps-and-extensions.md)
