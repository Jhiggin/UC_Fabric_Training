# Module 5: Bronze Layer -- Raw Data Ingestion

## What You'll Learn

- The philosophy behind the Bronze layer
- Why every column is `VARCHAR(500)`
- How to create Bronze tables
- How to use **Copy Data** pipeline activities to load CSV data from Lakehouse to Warehouse
- How to validate that ingestion succeeded

---

## Bronze Layer Philosophy

The Bronze layer has a single job: **get the data in without losing anything**. There are no transformations, no type casting, and no filtering. Every row from the source CSV is loaded exactly as-is.

This approach has several advantages:

- **Ingestion never fails** due to data type mismatches (everything is a string)
- **Raw data is preserved** for auditing, debugging, and reprocessing
- **Quality issues are visible** -- you can query Bronze to see exactly what the source systems sent
- **Decoupled from transformations** -- changes to Silver logic do not require re-ingestion

---

## Why All VARCHAR?

Consider what happens when a temperature column contains `"not recorded"` or a date column has `01/15/2024` mixed with `2024-01-15`. If the table defined these as `DECIMAL` or `DATE`, the load would fail.

By declaring every column as `VARCHAR(500)`, you guarantee:

1. Every row loads successfully regardless of content
2. You can inspect bad values before deciding how to handle them
3. Type conversion happens later in Silver where you have full control via `TRY_CAST`

---

## Creating Bronze Tables

Open your Data Warehouse SQL editor and run the table creation script.

**Script:** [`src/sql/01-bronze/01_create_bronze_tables.sql`](../src/sql/01-bronze/01_create_bronze_tables.sql)

This script creates six tables in the `bronze` schema:

| Table | Source CSV | Key Columns |
|-------|-----------|-------------|
| `bronze.raw_production_runs` | production_runs.csv | heat_id, furnace_id, steel_grade |
| `bronze.raw_quality_inspections` | quality_inspections.csv | inspection_id, heat_id, test_type |
| `bronze.raw_equipment_sensors` | equipment_sensors.csv | sensor_id, equipment_id, reading_time |
| `bronze.raw_material_inventory` | material_inventory.csv | material_id, material_type, supplier |
| `bronze.raw_defect_records` | defect_records.csv | defect_id, heat_id, defect_type |
| `bronze.raw_production_orders` | production_orders.csv | order_id, customer, product_type |

### Metadata Columns

Every Bronze table includes two metadata columns:

```sql
_loaded_at    DATETIME2(6),
_source_file  VARCHAR(500)
```

- **`_loaded_at`**: Records when data arrived. Since Fabric Data Warehouse does not support `DEFAULT` constraints, this column is populated by a post-load UPDATE statement (see below).
- **`_source_file`**: Records which file a row came from. Also populated by the post-load UPDATE.

---

## Loading Data with Copy Data Activities

Bronze ingestion is handled using **Copy Data** activities in a Fabric Data Pipeline. This approach is preferred over `COPY INTO` SQL statements because:

- The Copy Data activity provides a **visual UI** for selecting source and destination
- **Authentication to OneLake is automatic** -- no need to construct ABFSS paths
- Built-in **retry logic, monitoring, and error handling**
- All 6 loads can run **in parallel** as separate activities

### Setting Up Each Copy Data Activity

For each of the six CSV files, create a Copy Data activity in your pipeline:

1. **Source Configuration:**
   - **Data store type:** Workspace
   - **Workspace data store type:** Lakehouse
   - **Lakehouse:** Select your Lakehouse
   - **Root folder:** Files
   - **File path:** `steel-manufacturing/<filename>.csv`
   - **File format:** DelimitedText
   - **Column delimiter:** Comma (`,`)
   - **Row delimiter:** Line feed (`\n`)
   - **First row as header:** Checked

2. **Destination Configuration:**
   - **Data store type:** Workspace
   - **Workspace data store type:** Data Warehouse
   - **Data Warehouse:** Select your warehouse
   - **Table:** Select the corresponding `bronze.raw_*` table

3. **Mapping:** Click **Import schemas** and verify that CSV columns align 1:1 with the table columns (excluding `_loaded_at` and `_source_file`).

Repeat for all six tables:

| Activity Name | Source File | Destination Table |
|---------------|-------------|-------------------|
| Copy_ProductionRuns | production_runs.csv | bronze.raw_production_runs |
| Copy_QualityInspections | quality_inspections.csv | bronze.raw_quality_inspections |
| Copy_EquipmentSensors | equipment_sensors.csv | bronze.raw_equipment_sensors |
| Copy_MaterialInventory | material_inventory.csv | bronze.raw_material_inventory |
| Copy_DefectRecords | defect_records.csv | bronze.raw_defect_records |
| Copy_ProductionOrders | production_orders.csv | bronze.raw_production_orders |

**Reference:** [`src/sql/01-bronze/02_copy_into_bronze.sql`](../src/sql/01-bronze/02_copy_into_bronze.sql) documents the column mappings and includes post-load metadata UPDATE statements.

### Stamping Metadata Columns

After each Copy Data activity completes, the pipeline calls `bronze.sp_post_load` with the table name and source file to stamp the `_loaded_at` and `_source_file` audit columns. A separate pipeline Script activity then logs load completion to the watermark table. See the next section for details.

> **Note:** The inline UPDATE statements previously shown here have been moved into [`bronze.sp_post_load`](../src/sql/01-bronze/05_sp_post_load_stamp.sql). Watermark logging is handled by a separate pipeline Script activity that calls `dbo.sp_complete_load` in `steel_control_db`.

---

## Idempotent Loading with the Watermark Pattern

Bronze is an **append-only** layer that retains history across loads. Each pipeline run appends new data alongside previously loaded batches, so you never have to re-pull from the source to recover past data.

A combination of warehouse stored procedures and pipeline Script activities guarantees idempotent, auditable loads. The warehouse SPs are **parameterized** — the pipeline passes `@table_name` and `@source_file`, so the same SPs work for any Bronze table without code changes. In the pipeline, a single **ForEach** activity iterates over a JSON array of table/file pairs and runs a five-step chain for each entry in parallel: **Start_Watermark SP** → **Pre_Load SP** → **Copy Data** → **Post_Load SP** → **Complete_Watermark SP**. Adding a new Bronze table is as simple as adding an entry to the array. If a pipeline run is re-triggered after a failure, the start-watermark step marks stuck rows as FAILED and the pre-load step cleans up only the orphaned rows from the failed attempt — it does **not** truncate the entire table.

### Per-Table Pre-Load: `bronze.sp_pre_load`

The pipeline calls this SP once per table **inside** the ForEach loop, **before** the corresponding Copy Data activity. It accepts one parameter:

| Parameter | Example |
|-----------|---------|
| `@table_name` | `'bronze.raw_production_runs'` |

It handles one thing:

1. **Cleans up orphaned rows** — deletes rows where `_loaded_at IS NULL` (remnants of a failed previous load that was never stamped). Uses dynamic SQL so it works for any table.

Watermark operations (marking stuck rows as FAILED, inserting a STARTED row) are handled by a separate pipeline Script activity that calls `dbo.sp_start_load` in `steel_control_db` before this SP runs.

**Script:** [`src/sql/01-bronze/04_sp_pre_load_truncate.sql`](../src/sql/01-bronze/04_sp_pre_load_truncate.sql)

```sql
EXEC bronze.sp_pre_load
    @table_name = 'bronze.raw_production_runs';
```

### Per-Table Post-Load: `bronze.sp_post_load`

The pipeline calls this SP once per table **inside** the ForEach loop, **after** the corresponding Copy Data activity succeeds. It accepts two parameters:

| Parameter | Example |
|-----------|---------|
| `@table_name` | `'bronze.raw_production_runs'` |
| `@source_file` | `'production_runs.csv'` |

It handles one thing:

1. **Stamps `_loaded_at` and `_source_file`** on every newly loaded row (where `_loaded_at IS NULL`). Uses dynamic SQL so it works for any table.

Watermark completion (updating STARTED to COMPLETED with row counts) is handled by a separate pipeline Script activity that calls `dbo.sp_complete_load` in `steel_control_db` after this SP runs.

**Script:** [`src/sql/01-bronze/05_sp_post_load_stamp.sql`](../src/sql/01-bronze/05_sp_post_load_stamp.sql)

```sql
EXEC bronze.sp_post_load
    @table_name  = 'bronze.raw_production_runs',
    @source_file = 'production_runs.csv';
```

### Cross-Database Watermark Pattern

The watermark table lives in `steel_control_db` (a Fabric SQL Database) rather than in the Warehouse. This is a deliberate design choice for two reasons:

1. **Row-level locking** — the SQL Database uses traditional SQL Server row-level locking, so concurrent writes from parallel ForEach iterations work correctly. If the watermark table lived in the Fabric Warehouse (which uses snapshot isolation), multiple parallel pipeline activities writing to the same table would cause update conflicts.

2. **Cross-database DML limitation** — Fabric Warehouse does not support cross-database DML (`INSERT`, `UPDATE`, `DELETE`) to a SQL Database. While cross-database `SELECT` works, warehouse stored procedures cannot write to `steel_control_db` directly.

To work around this, the pipeline uses **separate Script activities connected to `steel_control_db`** that call stored procedures living in the SQL Database:

- **Start_Watermark** calls `dbo.sp_start_load` — marks stuck rows as FAILED and inserts a STARTED row
- **Complete_Watermark** calls `dbo.sp_complete_load` — updates STARTED to COMPLETED with row counts

These stored procedures are defined in [`src/sql/00-setup/03_create_watermark_sps.sql`](../src/sql/00-setup/03_create_watermark_sps.sql). Because they execute within `steel_control_db`, they can freely write to `dbo.load_watermark` without any cross-database limitations.

### The Watermark Table: `[steel_control_db].dbo.load_watermark`

The watermark table lives in the `steel_control_db` Fabric SQL Database (not in the Warehouse). It is a shared control table used across all medallion layers. For Bronze, it tracks:

| Column | Purpose |
|--------|---------|
| `layer` | Always `'BRONZE'` for these entries |
| `table_name` | Which Bronze table was loaded |
| `source_file` | The CSV file name |
| `load_status` | `STARTED`, `COMPLETED`, or `FAILED` |
| `rows_inserted` | Row count after load (populated by the Complete_Watermark Script activity) |
| `load_started_at` | When the Start_Watermark Script activity ran |
| `load_completed_at` | When the Complete_Watermark Script activity finished (or when marked FAILED) |

### Why This Prevents Duplicate Data

Bronze is append-only, so previously loaded data is **never deleted** during a normal load. Duplicates are prevented through the orphan-cleanup pattern:

1. **Clean up orphans** (pre-load) — deletes only rows where `_loaded_at IS NULL` (remnants of a failed previous load)
2. **Append new data** from CSVs (Copy Data activities) — new rows arrive with `_loaded_at = NULL`
3. **Stamp metadata and mark complete** (post-load) — sets `_loaded_at` on the new rows, proving they belong to a successful load

If the pipeline fails between steps 2 and 3, the next run's pre-load step will delete those unstamped rows before Copy Data re-appends them — no duplicates.

The validation script ([`03_bronze_validation.sql`](../src/sql/01-bronze/03_bronze_validation.sql)) includes queries to detect orphaned loads (`load_status = 'STARTED'` or `'FAILED'`).

---

## Validating Bronze Ingestion

After loading, run the validation script to confirm data arrived correctly.

**Script:** [`src/sql/01-bronze/03_bronze_validation.sql`](../src/sql/01-bronze/03_bronze_validation.sql)

### Check 1: Row Counts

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

Expected results (full data set):

| table_name | row_count |
|------------|-----------|
| raw_defect_records | 1,200 |
| raw_equipment_sensors | 50,000 |
| raw_material_inventory | 500 |
| raw_production_orders | 300 |
| raw_production_runs | 2,000 |
| raw_quality_inspections | 8,000 |

### Check 2: Sample Rows

```sql
SELECT TOP 5 * FROM bronze.raw_production_runs;
```

Look for:
- Mixed date formats (some rows have `2024-01-15 06:30:00`, others have `01/15/2024 08:00:00`)
- Inconsistent casing (`304L` vs. `316l` vs. `a36`)
- Trailing whitespace in shift values (`Swing  ` vs. `Swing`)
- NULL values in energy_kwh and scrap_percentage columns

### Check 3: Metadata

```sql
SELECT TOP 5 _loaded_at, _source_file
FROM bronze.raw_production_runs;
```

The `_loaded_at` column should contain a recent timestamp if you ran the metadata UPDATE script. The `_source_file` column should show the CSV filename.

### Check 4: Spot-Check Quality Issues

```sql
-- See the inconsistent casing in steel grades
SELECT DISTINCT steel_grade
FROM bronze.raw_production_runs
ORDER BY steel_grade;

-- See the different date formats
SELECT DISTINCT LEFT(start_time, 10) AS date_prefix
FROM bronze.raw_production_runs
ORDER BY date_prefix;
```

These quality issues are expected and will be resolved in [Module 6](06-silver-layer-transformations.md).

---

## Common Issues and Troubleshooting

### "Copy Data activity fails"

- Verify the Lakehouse source path is correct and CSV files exist in `Files/steel-manufacturing/`
- Check that the Lakehouse and Warehouse are in the same workspace
- Review the column mapping to ensure source and destination columns align

### "Copy Data succeeds but row count is 0"

- Confirm "First row as header" is checked in the source settings
- Check that the CSV files are not empty
- Verify the column count in the mapping matches the CSV

### "Some columns have extra quotes or escape characters"

- Ensure the file format is set to DelimitedText with double-quote as the quote character
- Verify the CSV files use standard double-quote escaping

### "The _loaded_at column is NULL"

- The metadata columns are not populated by the Copy Data activity itself
- Run the post-load UPDATE script (shown above) to stamp these values

---

## Summary

You created six Bronze tables with all-VARCHAR columns and loaded raw CSV data using Copy Data pipeline activities. The data is now in the warehouse exactly as it appeared in the source files -- complete with quality issues like mixed dates, inconsistent casing, and NULL values. The validation queries confirmed that row counts match and you can see the quality issues that the Silver layer will address.

---

**Next Module:** [Module 6: Silver Layer Transformations](06-silver-layer-transformations.md)
