# Pipeline Design: pl-steel-medallion-etl

## Overview

This document describes the end-to-end ETL pipeline for the Steel Manufacturing
Medallion Architecture demo. The pipeline orchestrates data movement from Bronze
(raw ingestion) through Silver (cleansed/typed) to Gold (star schema) using
Microsoft Fabric Data Pipeline activities.

## Architecture Diagram

```
                        pl-steel-medallion-etl
 ============================================================================

 STAGE 1: BRONZE
 ------------------------------------------------
  +---------------------------------------------------------------+
  | ForEach: Load_Bronze_Tables  (parallel, batch count = 6)      |
  |                                                               |
  | Items: [{schema, table, file}, ...] -- 6 entries              |
  |                                                               |
  |  Inside the loop (5 activities, wired sequentially):                                          |
  |  +----------------+  +---------------+  +--------------+  +-----------------+  +----------------+ |
  |  | Script:        |->| SP:           |->| Copy Data    |->| SP:             |->| Script:        | |
  |  | Start_         |  | sp_pre_load   |  | (append CSV) |  | sp_post_load    |  | Complete_      | |
  |  | Watermark      |  | (cleanup)     |  |              |  | (stamp rows)    |  | Watermark      | |
  |  | (SQL DB)       |  | (warehouse)   |  |              |  | (warehouse)     |  | (SQL DB)       | |
  |  +----------------+  +---------------+  +--------------+  +-----------------+  +----------------+ |
  +---------------------------------------------------------------+
                      | On Success
                      v
 STAGE 2: SILVER (Transform Stored Procedures)
 ----------------------------------------------
               +--------------------------------+
               | sp_transform_production_runs   |  <-- runs first (other SPs
               +--------------------------------+      may depend on it)
                             |
                             | On Success
                             v
  +---------------------+  +---------------------+  +-------------------------+
  | sp_transform_       |  | sp_transform_       |  | sp_transform_           |
  | quality_inspections |  | equipment_readings  |  | material_inventory      |
  +---------------------+  +---------------------+  +-------------------------+
  +---------------------+  +-------------------------+
  | sp_transform_       |  | sp_transform_           |
  | defect_records      |  | production_orders       |
  +---------------------+  +-------------------------+
            |                        |
            +------------------------+
                        | On Success (all)
                        v
 STAGE 3: GOLD (Dimensions then Facts)
 ----------------------------------------
  +------------------+  +---------------------+  +-----------------------+
  | sp_load_dim_date |  | sp_load_dim_        |  | sp_load_dim_          |
  |                  |  |    equipment         |  |    steel_grade        |
  +------------------+  +---------------------+  +-----------------------+
  +------------------+  +---------------------+
  | sp_load_dim_     |  | sp_load_dim_        |
  |    customer      |  |    defect_type      |
  +------------------+  +---------------------+
            |                     |
            +---------------------+
                        | On Success (all)
                        v
  +---------------------+  +---------------------+  +---------------------+
  | sp_load_fact_       |  | sp_load_fact_       |  | sp_load_fact_       |
  |    production       |  |    quality          |  |    defects          |
  +---------------------+  +---------------------+  +---------------------+
                                     |
                                     v
                              PIPELINE COMPLETE
```

## Stage Details

### Stage 1: Bronze Layer (Raw Ingestion)

Bronze has one top-level activity on the main pipeline canvas:

1. **Load_Bronze_Tables** — ForEach with 6 parallel iterations, each with 5 sequential inner activities (watermark start, orphan cleanup, copy, row stamping, watermark completion)

> **Why watermark operations run inside the ForEach:** The `load_watermark` table
> lives in `steel_control_db`, a Fabric SQL Database that uses traditional row-level
> locking, so concurrent ForEach iterations can safely write to their own watermark
> rows without conflicts. However, Fabric Warehouse cannot perform cross-database DML
> (INSERT/UPDATE/DELETE) to a SQL Database — only cross-database SELECTs are supported.
> To bridge this gap, watermark writes are handled by **Script activities connected to
> `steel_control_db`** that call `dbo.sp_start_load` and `dbo.sp_complete_load`. These
> Script activities run inside the ForEach alongside the warehouse Stored Procedure
> activities (`bronze.sp_pre_load` and `bronze.sp_post_load`), which handle only local
> warehouse operations.

#### ForEach: Load_Bronze_Tables

A single **ForEach** activity iterates over 6 table/file configurations. The loop
runs in parallel (batch count = 6), and each iteration executes five activities
sequentially: **Start_Watermark → Pre_Load SP → Copy Data → Post_Load SP → Complete_Watermark**.

The per-table activities are **parameterized** — the pipeline passes `@item().schema`,
`@item().table`, and `@item().file` so the same activities work for any Bronze table.
Adding a new table requires only a new entry in the ForEach items array.

**ForEach items expression** (enter via **Add dynamic content** in the Items field):

```
@json('[{"schema":"bronze","table":"raw_production_runs","file":"production_runs.csv"},{"schema":"bronze","table":"raw_quality_inspections","file":"quality_inspections.csv"},{"schema":"bronze","table":"raw_equipment_sensors","file":"equipment_sensors.csv"},{"schema":"bronze","table":"raw_material_inventory","file":"material_inventory.csv"},{"schema":"bronze","table":"raw_defect_records","file":"defect_records.csv"},{"schema":"bronze","table":"raw_production_orders","file":"production_orders.csv"}]')
```

> Fabric requires an *expression* for ForEach items, not a raw JSON literal.
> Wrapping the JSON string in `@json(...)` tells the engine to parse it as an array.
>
> The `schema` and `table` are separate because Copy Data needs them as distinct
> destination fields. The SPs receive the combined form via `@{item().schema}.@{item().table}`.

**Activities inside the loop:**

| Activity | Type | Connection | Procedure / Script | Parameters |
|----------|------|------------|-------------------|------------|
| Start_Watermark | Script | `steel_control_db` | `EXEC dbo.sp_start_load @layer='BRONZE', @table_name=..., @source_file=...` | Via inline SQL |
| Pre_Load | Stored Procedure | `steel_warehouse` | `bronze.sp_pre_load` | `@table_name` = `@{item().schema}.@{item().table}` |
| Copy_Bronze_Table | Copy Data | — | Source: `steel-manufacturing/@{item().file}`, Dest schema: `@{item().schema}`, Dest table: `@{item().table}` | — |
| Post_Load | Stored Procedure | `steel_warehouse` | `bronze.sp_post_load` | `@table_name` = `@{item().schema}.@{item().table}`, `@source_file` = `@item().file` |
| Complete_Watermark | Script | `steel_control_db` | `EXEC dbo.sp_complete_load @table_name=..., @rows_inserted=...` | Via inline SQL |

**Start_Watermark** (Script activity) connects to `steel_control_db` and runs
inline SQL: `EXEC dbo.sp_start_load @layer = 'BRONZE', @table_name = '@{item().schema}.@{item().table}', @source_file = '@{item().file}'`.
This marks any stuck STARTED watermark rows as FAILED and inserts a new STARTED
watermark row for this table.

**`bronze.sp_pre_load`** cleans up orphaned rows from any previously failed load
(DELETE WHERE `_loaded_at IS NULL`). Uses dynamic SQL so it works for any table.
It does NOT touch the watermark table.

**`bronze.sp_post_load`** stamps `_loaded_at` and `_source_file` on newly loaded
rows. Uses dynamic SQL so it works for any table. It does NOT touch the watermark
table.

**Complete_Watermark** (Script activity) connects to `steel_control_db` and runs
inline SQL: `EXEC dbo.sp_complete_load @table_name = '@{item().schema}.@{item().table}', @rows_inserted = @{activity('Copy_Bronze_Table').output.rowsCopied}`.
This marks the watermark entry from STARTED to COMPLETED and records the row count.
The row count comes from the Copy Data activity output expression
`@activity('Copy_Bronze_Table').output.rowsCopied`.

### Stage 2: Silver Layer (Cleanse and Type)

**Activity Type:** Stored Procedure

The production runs transform runs first because other Silver procedures
(quality inspections, defect records) may join back to `silver.production_runs`
for lookups.

| Activity Name                  | Stored Procedure                        | Depends On            |
|--------------------------------|-----------------------------------------|-----------------------|
| Transform_ProductionRuns       | silver.sp_transform_production_runs     | Load_Bronze_Tables    |
| Transform_QualityInspections   | silver.sp_transform_quality_inspections | Transform_ProductionRuns |
| Transform_EquipmentReadings    | silver.sp_transform_equipment_readings  | Transform_ProductionRuns |
| Transform_MaterialInventory    | silver.sp_transform_material_inventory  | Transform_ProductionRuns |
| Transform_DefectRecords        | silver.sp_transform_defect_records      | Transform_ProductionRuns |
| Transform_ProductionOrders     | silver.sp_transform_production_orders   | Transform_ProductionRuns |

**Parallelism:** After `Transform_ProductionRuns` completes, the remaining 5
run in parallel.

### Stage 3: Gold Layer (Star Schema)

**Activity Type:** Stored Procedure

Dimensions load first (parallel), then facts (parallel, after all dims finish).

| Activity Name           | Stored Procedure              | Depends On                |
|-------------------------|-------------------------------|---------------------------|
| Load_DimDate            | gold.sp_load_dim_date         | All Stage 2 complete      |
| Load_DimEquipment       | gold.sp_load_dim_equipment    | All Stage 2 complete      |
| Load_DimSteelGrade      | gold.sp_load_dim_steel_grade  | All Stage 2 complete      |
| Load_DimCustomer        | gold.sp_load_dim_customer     | All Stage 2 complete      |
| Load_DimDefectType      | gold.sp_load_dim_defect_type  | All Stage 2 complete      |
| Load_FactProduction     | gold.sp_load_fact_production  | All Dim loads complete    |
| Load_FactQuality        | gold.sp_load_fact_quality     | All Dim loads complete    |
| Load_FactDefects        | gold.sp_load_fact_defects     | All Dim loads complete    |

## Step-by-Step: Creating the Pipeline in Fabric UI

### Prerequisites

- A Fabric workspace with a Data Warehouse and a Lakehouse
- CSV files uploaded to the Lakehouse under `Files/steel-manufacturing/`
- All schemas (bronze, silver, gold) created
- All Silver and Gold stored procedures deployed

### Steps

1. **Open your Fabric workspace** and select **+ New item > Data pipeline**.
   Name it `pl-steel-medallion-etl`.

2. **Add Stage 1 activity (Bronze):**

   **ForEach: Load_Bronze_Tables:**
   - Drag a **ForEach** activity onto the canvas, name it `Load_Bronze_Tables`.
   - This activity has no upstream dependencies — it runs first.
   - **Settings:** Uncheck Sequential, set Batch count to 6, enter the
     `@json(...)` items expression (see Stage 1 details above).
   - Open the ForEach inner canvas (pencil icon) and add 5 activities:
     - **Script** `Start_Watermark`: connection `steel_control_db`, inline SQL:
       `EXEC dbo.sp_start_load @layer = 'BRONZE', @table_name = '@{item().schema}.@{item().table}', @source_file = '@{item().file}'`.
     - **Stored Procedure** `Pre_Load`: connection `steel_warehouse`,
       procedure `bronze.sp_pre_load`,
       param `@table_name` = `@{item().schema}.@{item().table}`.
     - **Copy Data** `Copy_Bronze_Table`: source path
       `steel-manufacturing/@{item().file}`, dest schema `@{item().schema}`,
       dest table `@{item().table}`.
     - **Stored Procedure** `Post_Load`: connection `steel_warehouse`,
       procedure `bronze.sp_post_load`,
       params `@table_name` = `@{item().schema}.@{item().table}`,
       `@source_file` = `@item().file`.
     - **Script** `Complete_Watermark`: connection `steel_control_db`, inline SQL:
       `EXEC dbo.sp_complete_load @table_name = '@{item().schema}.@{item().table}', @rows_inserted = @{activity('Copy_Bronze_Table').output.rowsCopied}`.
   - Wire them sequentially: Start_Watermark → Pre_Load → Copy_Bronze_Table → Post_Load → Complete_Watermark.

3. **Add Stage 2 activities (Silver):**
   - Drag a **Stored Procedure** activity for `Transform_ProductionRuns`.
     - **Settings:** Select your warehouse, schema `silver`, procedure
       `sp_transform_production_runs`.
   - Draw an **On Success** dependency arrow from `Load_Bronze_Tables`
     to `Transform_ProductionRuns`.
   - Add 5 more Stored Procedure activities for the remaining Silver SPs.
   - Draw an **On Success** arrow from `Transform_ProductionRuns` to each of
     the 5 parallel Silver activities.

4. **Add Stage 3 activities (Gold):**
   - Add 5 **Stored Procedure** activities for the dimension loads.
   - Draw **On Success** arrows from **all 5 remaining Stage 2 activities** to
     each dimension load activity.
   - Add 3 **Stored Procedure** activities for the fact loads.
   - Draw **On Success** arrows from **all 5 dimension activities** to each
     fact load activity.

5. **Validate and Save:**
   - Click **Validate** on the pipeline toolbar to check for configuration
     errors.
   - Click **Save**.

6. **Run the Pipeline:**
   - Click **Run** to execute a manual trigger.
   - Monitor progress in the **Output** tab at the bottom of the canvas.

## Activity Configuration Details

### Copy Data Activities (Stage 1 - Bronze Ingestion)

| Setting                          | Value                                         |
|----------------------------------|-----------------------------------------------|
| Type                             | Copy Data                                     |
| Source data store type           | Workspace > Lakehouse                         |
| Source root folder               | Files                                         |
| Source file path                 | `steel-manufacturing/<filename>.csv`          |
| Source file format               | DelimitedText, comma-delimited, first row = header |
| Destination data store type      | Workspace > Data Warehouse                    |
| Destination table                | `bronze.raw_<table_name>`                     |
| Mapping                          | Import schemas, verify 1:1 column alignment   |

### Stored Procedure Activities (Stages 2 and 3)

| Setting           | Value                                                |
|-------------------|------------------------------------------------------|
| Type              | Stored Procedure                                     |
| Connection        | Your Data Warehouse connection                       |
| Procedure name    | `schema.sp_procedure_name`                           |
| Parameters        | None required                                        |

## Dependency Wiring Summary

```
ForEach: Load_Bronze_Tables (6 iterations in parallel, each: Start_Watermark -> Pre_Load -> Copy -> Post_Load -> Complete_Watermark)
Load_Bronze_Tables       ---On Success---> Transform_ProductionRuns
Transform_ProductionRuns ---On Success---> 5 remaining Silver SPs (parallel)
All Silver SPs (6 total) ---On Success---> 5 Dimension SPs (parallel)
All 5 Dimension SPs      ---On Success---> 3 Fact SPs (parallel)
```

Use the **On Success** condition for all dependency arrows. This ensures
downstream activities only execute when upstream activities complete without
error.

## Error Handling Recommendations

1. **Retry Policy:** Configure each activity with a retry count of 1 and a
   retry interval of 30 seconds to handle transient warehouse errors.

2. **Timeout:** Set activity timeouts to 30 minutes for Copy Data and stored
   procedure activities. Adjust based on data volume.

3. **Failure Notification:** Add a **Web** or **Teams** activity at the end of
   the pipeline with an **On Failure** dependency from critical activities to
   send alerts on failure.

4. **Logging:** Each Silver stored procedure logs row counts to the output.
   Review the pipeline run output for validation.

5. **Idempotency:** Bronze is append-only — the pre-load SP cleans up orphaned
   rows from failed loads (not a full truncate), preserving load history. Silver
   and Gold stored procedures use MERGE to upsert data. All layers are safe
   to re-run. The `[steel_control_db].dbo.load_watermark` table tracks every
   load with status, row counts, and timestamps for full auditability.

## Dual-Connection Pattern

The pipeline uses two data connections:

1. **Fabric Warehouse (`steel_warehouse`)** — used by Copy Data activities (destination
   tables) and warehouse Stored Procedure activities (`bronze.sp_pre_load`,
   `bronze.sp_post_load`, all Silver and Gold SPs). These SPs handle only local
   warehouse operations.
2. **Fabric SQL Database (`steel_control_db`)** — used by Script activities that call
   watermark stored procedures (`dbo.sp_start_load`, `dbo.sp_complete_load`). Hosts the
   `dbo.load_watermark` table for load tracking and auditability.

Fabric Warehouse does not support cross-database DML (INSERT/UPDATE/DELETE) to a SQL
Database — only cross-database SELECTs are supported. Pipeline Script activities bridge
this gap by connecting directly to `steel_control_db` to execute the watermark stored
procedures. The warehouse SPs (`bronze.sp_pre_load` and `bronze.sp_post_load`) handle
only local warehouse operations (orphan cleanup and row stamping respectively).

## Monitoring and Troubleshooting

- **Pipeline Runs:** Navigate to your pipeline and click the **Run history**
  tab to see past executions with status, duration, and error details.

- **Activity-Level Details:** Click on any activity in a pipeline run to see
  its input, output, and error messages.

- **Common Issues:**
  - Copy Data fails: Verify the Lakehouse source path is correct and the CSV
    files exist in `Files/steel-manufacturing/`. Check the column mapping.
  - Stored procedure fails: Run the SP manually in the SQL editor to see the
    full error message.
  - Dimension key mismatches: Run `12_gold_validation.sql` to check for orphan
    foreign keys and unknown member usage.

- **Performance Tuning:** If the pipeline runs slowly, check whether the Data
  Warehouse capacity is appropriately sized. Consider running during off-peak
  hours.
