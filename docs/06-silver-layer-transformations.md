# Module 6: Silver Layer -- Data Cleansing and Transformation

## What You'll Learn

- The philosophy behind the Silver layer
- How each transformation pattern works (TRY_CAST, TRIM, deduplication, FK validation, etc.)
- Why stored procedures are the right choice for Fabric pipelines
- How to execute the transformations and validate results

---

## Silver Layer Philosophy

The Silver layer has three goals:

1. **Type the data** -- convert VARCHAR strings to proper types (DATETIME2, DECIMAL, INT)
2. **Clean the data** -- remove whitespace, standardize casing, handle NULLs
3. **Validate the data** -- flag bad rows with `_is_valid = 0` rather than deleting them

The Silver layer does **not** model the data for analytics (that is the Gold layer's job). It produces clean, trustworthy, typed tables that any downstream consumer can rely on.

---

## Silver Table Design

The Silver tables are defined in [`src/sql/02-silver/01_create_silver_tables.sql`](../src/sql/02-silver/01_create_silver_tables.sql). Key design differences from Bronze:

| Feature | Bronze | Silver |
|---------|--------|--------|
| Column types | All `VARCHAR(500)` | Proper types (`DATETIME2`, `DECIMAL`, `INT`, `VARCHAR(N)`) |
| Primary key | None | `IDENTITY(1,1)` surrogate key on each table |
| Validation | None | `_is_valid BIT` column flags problematic rows |
| Derived columns | None | `duration_minutes`, `temp_variance_celsius`, `measurement_variance`, `severity_rank`, `lead_time_days` |
| Audit | `_loaded_at`, `_source_file` | `_transformed_at` |

Run the table creation script before executing any stored procedures:

```sql
-- Run: src/sql/02-silver/01_create_silver_tables.sql
```

---

## Transformation Patterns

Each stored procedure applies a combination of these patterns. Understanding them individually will help you read the SQL.

### Pattern 1: Date Parsing with TRY_CAST

**Problem:** Dates arrive in mixed formats (`2024-01-15` and `01/15/2024`).

**Solution:** `TRY_CAST` returns `NULL` on failure instead of throwing an error, allowing both formats to convert successfully.

```sql
TRY_CAST(TRIM(start_time) AS DATETIME2)  AS start_time
```

`TRY_CAST` handles both `2024-01-15 06:30:00` and `01/15/2024 08:00:00` because SQL Server recognizes multiple date formats when casting to `DATETIME2`.

### Pattern 2: String Standardization with UPPER(TRIM())

**Problem:** Values have inconsistent casing (`304L`, `304l`, `304L  `) and trailing whitespace.

**Solution:** `UPPER(TRIM(...))` normalizes to uppercase without whitespace.

```sql
UPPER(TRIM(steel_grade))  AS steel_grade
```

Before: `304L`, `304l`, `304L  `, `304l  `
After: all become `304L`

### Pattern 3: Deduplication with ROW_NUMBER()

**Problem:** Equipment sensor data contains duplicate readings (same sensor_id + reading_time).

**Solution:** Use `ROW_NUMBER()` to assign a sequence within each group and keep only the first row (most recently loaded).

```sql
SELECT ...
FROM (
    SELECT
        ...,
        ROW_NUMBER() OVER (
            PARTITION BY TRIM(sensor_id), TRIM(reading_time)
            ORDER BY _loaded_at DESC
        ) AS rn
    FROM bronze.raw_equipment_sensors
) deduped
WHERE rn = 1;
```

This pattern is in [`src/sql/02-silver/04_sp_transform_equipment_readings.sql`](../src/sql/02-silver/04_sp_transform_equipment_readings.sql).

### Pattern 4: Orphan Foreign Key Detection

**Problem:** Quality inspections and defect records reference `heat_id` values that do not exist in production runs (orphan FKs injected at 1%).

**Solution:** LEFT JOIN to the Silver production_runs table and flag orphans as invalid.

```sql
FROM bronze.raw_quality_inspections qi
LEFT JOIN silver.production_runs pr
    ON TRIM(qi.heat_id) = pr.heat_id
...
CASE
    WHEN pr.heat_id IS NULL THEN 0  -- orphan FK
    ELSE 1
END AS _is_valid
```

Orphan rows are kept but flagged -- not deleted. This preserves them for investigation.

### Pattern 5: Range Validation and _is_valid Flag

**Problem:** Some sensor readings have physically impossible values (temperature > 2000, negative pressure).

**Solution:** A `CASE` expression evaluates business rules and sets `_is_valid` accordingly.

```sql
CASE
    WHEN temperature > 2000
      OR pressure < 0
      OR vibration > 100
      OR reading_time IS NULL
    THEN 0
    ELSE 1
END AS _is_valid
```

The Gold layer filters on `WHERE _is_valid = 1`, excluding bad rows from analytics while preserving them in Silver for auditing.

### Pattern 6: Derived Column Calculations

**Problem:** Useful business metrics are not in the raw data.

**Solution:** Calculate derived columns during transformation.

| Derived Column | Calculation | Table |
|---------------|-------------|-------|
| `temp_variance_celsius` | `actual_temp - target_temp` | production_runs |
| `duration_minutes` | `DATEDIFF(MINUTE, start_time, end_time)` | production_runs |
| `measurement_variance` | `measurement - target_value` | quality_inspections |
| `severity_rank` | `CASE` mapping severity to 1-4 | defect_records |
| `lead_time_days` | `DATEDIFF(DAY, order_date, due_date)` | production_orders |

### Pattern 7: COALESCE for NULL Handling

**Problem:** Some numeric values are NULL (energy_kwh, scrap_percentage, cost_per_kg, coolant_flow).

**Solution:** `COALESCE` provides a default value (typically 0) so downstream calculations do not propagate NULLs.

```sql
COALESCE(TRY_CAST(TRIM(energy_kwh) AS DECIMAL(10,2)), 0)  AS energy_kwh
```

---

## Why Stored Procedures?

Each Silver transformation is implemented as a stored procedure (`CREATE OR ALTER PROCEDURE`). This design choice supports:

| Benefit | Explanation |
|---------|-------------|
| **Pipeline integration** | Fabric Data Pipelines can call stored procedures directly as activities |
| **Reusability** | Execute from the SQL editor, a pipeline, or any T-SQL client |
| **Atomicity** | Each procedure handles one table -- failures are isolated |
| **Idempotency** | Every procedure uses MERGE so re-running produces the same result without duplicates |

## MERGE Pattern

Silver stored procedures use the T-SQL `MERGE` statement instead of a `TRUNCATE TABLE` + `INSERT` approach. MERGE compares incoming Bronze rows against existing Silver rows using a **natural key** and either inserts new rows or updates existing ones in a single atomic operation.

### How It Works

```sql
MERGE silver.target_table AS tgt
USING (
    SELECT ... FROM bronze.raw_source_table ...
) AS src
ON tgt.natural_key = src.natural_key
WHEN MATCHED THEN
    UPDATE SET tgt.column1 = src.column1, ...
WHEN NOT MATCHED THEN
    INSERT (column1, ...) VALUES (src.column1, ...);
```

### Natural Key Matching

Each Silver SP matches on the business key that uniquely identifies a row in the source data:

| SP | Natural Key | Rationale |
|----|-------------|-----------|
| `sp_transform_production_runs` | `heat_id` | Each production run has a unique heat identifier |
| `sp_transform_quality_inspections` | `inspection_id` | Each inspection event is uniquely numbered |
| `sp_transform_equipment_readings` | `sensor_id` + `reading_time` | One reading per sensor per timestamp (after deduplication) |
| `sp_transform_materials` | `material_id` | Each material lot has a unique identifier |
| `sp_transform_defects` | `defect_id` | Each defect record is uniquely numbered |
| `sp_transform_production_orders` | `order_id` | Each order has a unique identifier |

### Benefits Over TRUNCATE + INSERT

| Aspect | TRUNCATE + INSERT | MERGE |
|--------|-------------------|-------|
| **Surrogate keys** | Reset on every load (IDENTITY restarts) | Preserved across loads |
| **Downstream references** | Broken if Gold holds old surrogate keys | Stable -- keys do not change |
| **Performance** | Full reload every time | Only touches changed/new rows |
| **Audit trail** | `_transformed_at` resets every run | Updated only for changed rows |

### Watermark Logging

Silver SPs do **not** write to the watermark table directly. Fabric Warehouse does not support cross-database DML (`INSERT`, `UPDATE`, `DELETE`) to a SQL Database, so the watermark logging is handled at the pipeline level instead.

After each Silver Stored Procedure activity completes, the pipeline runs a **Script activity connected to `steel_control_db`** that calls `dbo.sp_log_load` to record the transformation result. This SP inserts a single COMPLETED row into `dbo.load_watermark` with the layer, table name, row counts, and timing.

The Silver SPs still compute row counts internally (visible via `PRINT` statements for debugging), but the actual watermark write is performed by the pipeline Script activity where it can execute natively within `steel_control_db`.

---

## Stored Procedures

| Procedure | Script | Source | Target |
|-----------|--------|--------|--------|
| `silver.sp_transform_production_runs` | [`02_sp_transform_production_runs.sql`](../src/sql/02-silver/02_sp_transform_production_runs.sql) | `bronze.raw_production_runs` | `silver.production_runs` |
| `silver.sp_transform_quality_inspections` | [`03_sp_transform_quality_inspections.sql`](../src/sql/02-silver/03_sp_transform_quality_inspections.sql) | `bronze.raw_quality_inspections` | `silver.quality_inspections` |
| `silver.sp_transform_equipment_readings` | [`04_sp_transform_equipment_readings.sql`](../src/sql/02-silver/04_sp_transform_equipment_readings.sql) | `bronze.raw_equipment_sensors` | `silver.equipment_readings` |
| `silver.sp_transform_materials` | [`05_sp_transform_materials.sql`](../src/sql/02-silver/05_sp_transform_materials.sql) | `bronze.raw_material_inventory` | `silver.material_inventory` |
| `silver.sp_transform_defects` | [`06_sp_transform_defects.sql`](../src/sql/02-silver/06_sp_transform_defects.sql) | `bronze.raw_defect_records` | `silver.defect_records` |

> **Note:** There is no separate stored procedure for production orders in the current scripts. Production orders follow the same pattern as materials -- run the table creation and the data will be loaded during pipeline orchestration.

---

## Execution Order Matters

Silver transformations have dependencies:

```
silver.sp_transform_production_runs     <-- Must run FIRST
    │
    ├── silver.sp_transform_quality_inspections  (depends on production_runs for FK validation)
    ├── silver.sp_transform_equipment_readings   (independent)
    ├── silver.sp_transform_materials            (independent)
    └── silver.sp_transform_defects              (depends on production_runs for FK validation)
```

**production_runs must complete before quality_inspections and defects** because those procedures LEFT JOIN to `silver.production_runs` to validate foreign keys.

### Running the Transformations

First, create the stored procedures by running each `CREATE OR ALTER PROCEDURE` script. Then execute them in order:

```sql
-- Step 1: Create all Silver tables
-- Run: src/sql/02-silver/01_create_silver_tables.sql

-- Step 2: Create all stored procedures
-- Run each file: 02_sp_transform_production_runs.sql through 06_sp_transform_defects.sql

-- Step 3: Execute in dependency order
EXEC silver.sp_transform_production_runs;

-- These can run in parallel (or any order) after production_runs completes
EXEC silver.sp_transform_quality_inspections;
EXEC silver.sp_transform_equipment_readings;
EXEC silver.sp_transform_materials;
EXEC silver.sp_transform_defects;
```

---

## Validating Silver Transformations

### Row Count Comparison

```sql
SELECT 'bronze.raw_production_runs'    AS source, COUNT(*) AS cnt FROM bronze.raw_production_runs
UNION ALL
SELECT 'silver.production_runs',                  COUNT(*)       FROM silver.production_runs
UNION ALL
SELECT 'bronze.raw_equipment_sensors',            COUNT(*)       FROM bronze.raw_equipment_sensors
UNION ALL
SELECT 'silver.equipment_readings',               COUNT(*)       FROM silver.equipment_readings;
```

Silver row counts should be:
- **production_runs**: Same as Bronze (no rows are removed, just flagged)
- **equipment_readings**: Slightly lower than Bronze (duplicates removed)
- **Others**: Same as Bronze (all rows kept, some flagged invalid)

### Casing Standardization

```sql
-- All steel grades should be uppercase in Silver
SELECT DISTINCT steel_grade FROM silver.production_runs ORDER BY steel_grade;

-- Compare to Bronze (mixed case)
SELECT DISTINCT steel_grade FROM bronze.raw_production_runs ORDER BY steel_grade;
```

### Invalid Row Counts

```sql
SELECT
    'production_runs'      AS table_name,
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END) AS invalid_rows,
    COUNT(*) AS total_rows
FROM silver.production_runs
UNION ALL
SELECT
    'quality_inspections',
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*)
FROM silver.quality_inspections
UNION ALL
SELECT
    'equipment_readings',
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*)
FROM silver.equipment_readings
UNION ALL
SELECT
    'defect_records',
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    COUNT(*)
FROM silver.defect_records;
```

You should see a small number of invalid rows in each table, corresponding to the quality issue injection rates from the data generator.

### Derived Columns

```sql
-- Check that duration_minutes is calculated correctly
SELECT TOP 10
    heat_id,
    start_time,
    end_time,
    duration_minutes,
    temp_variance_celsius
FROM silver.production_runs
ORDER BY start_time;
```

---

## Summary

You created Silver tables with proper data types and executed stored procedures that apply seven transformation patterns: date parsing, string standardization, deduplication, FK validation, range checking, derived columns, and NULL handling. Invalid rows are flagged but not deleted, preserving full traceability. The Silver layer is now ready to feed the Gold star schema.

---

**Next Module:** [Module 7: Gold Layer Analytics Model](07-gold-layer-analytics-model.md)
