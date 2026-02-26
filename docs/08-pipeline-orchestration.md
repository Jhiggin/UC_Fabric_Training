# Module 8: Pipeline Orchestration

## What You'll Learn

- Why Data Pipelines are essential for production workflows
- How to design a three-stage pipeline architecture
- How to create a pipeline in the Fabric UI
- How to configure activities, dependencies, and parallel execution
- How to test, monitor, and schedule the pipeline

---

## Why Use Data Pipelines?

Running SQL scripts manually works for development, but production data warehouses need:

| Need | Pipeline Solution |
|------|-------------------|
| **Automation** | Pipelines execute the full Bronze-Silver-Gold flow with a single trigger |
| **Scheduling** | Run nightly, hourly, or on a cron schedule |
| **Dependency management** | Ensure production_runs transforms before quality_inspections |
| **Monitoring** | See run history, durations, and failure details in one place |
| **Error handling** | Retry failed activities or alert on failure |
| **Parallel execution** | Run independent activities simultaneously to minimize total runtime |

Fabric Data Pipelines are a managed orchestration service similar to Azure Data Factory. They use a visual drag-and-drop interface with activities that can run SQL scripts, stored procedures, notebooks, and more.

---

## Pipeline Architecture

The pipeline has three stages matching the medallion architecture layers:

```
┌─────────────────────────────────────────────────────────────────┐
│                  Steel Manufacturing Pipeline                    │
│                                                                  │
│  STAGE 1: Bronze                                                │
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │ ForEach: Load_Bronze_Tables  (parallel, batch count = 6)  │ │
│  │                                                            │ │
│  │  Inside the loop (5 activities, wired sequentially):                              │ │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌─────────────────┐  ┌──────────────────┐ │ │
│  │  │ Script:      │->│ SP:          │->│ Copy Data    │->│ SP:             │->│ Script:          │ │ │
│  │  │ Start_       │  │ sp_pre_load  │  │ (append CSV) │  │ sp_post_load    │  │ Complete_        │ │ │
│  │  │ Watermark    │  │ (cleanup)    │  │              │  │ (stamp rows)    │  │ Watermark        │ │ │
│  │  │ (SQL DB)     │  │ (warehouse)  │  │              │  │ (warehouse)     │  │ (SQL DB)         │ │ │
│  │  └──────────────┘  └──────────────┘  └──────────────┘  └─────────────────┘  └──────────────────┘ │ │
│  └────────────────────────────────────────────────────────────┘ │
│                     │ On Success                                 │
│                     ▼                                            │
│  STAGE 2: Silver (Stored Procedures)                            │
│  ┌─────────────────────────┐                                    │
│  │ sp_transform_           │                                    │
│  │   production_runs       │  (must run first)                  │
│  └────────────┬────────────┘                                    │
│       ┌───────┼───────┬───────────┐                             │
│       ▼       ▼       ▼           ▼                             │
│  ┌────────┐┌────────┐┌────────┐┌────────┐                      │
│  │quality ││equip-  ││mater-  ││defects │  (4 parallel)        │
│  │inspect.││ment    ││ials    ││        │                      │
│  └───┬────┘└───┬────┘└───┬────┘└───┬────┘                      │
│      └─────────┼─────────┼─────────┘                            │
│                │ All must succeed                                │
│                ▼                                                 │
│  STAGE 3: Gold (Stored Procedures)                              │
│  ┌────────┐┌──────────┐┌──────────┐┌────────┐┌───────────┐     │
│  │dim_date││dim_equip ││dim_grade ││dim_cust││dim_defect │     │
│  └───┬────┘└───┬──────┘└───┬──────┘└───┬────┘└────┬──────┘     │
│      └─────────┼───────────┼───────────┼──────────┘             │
│                │ All dims must succeed                           │
│                ▼                                                 │
│  ┌────────────┐┌────────────┐┌────────────┐                     │
│  │fact_       ││fact_       ││fact_       │  (3 parallel)       │
│  │production  ││quality     ││defects     │                     │
│  └────────────┘└────────────┘└────────────┘                     │
└─────────────────────────────────────────────────────────────────┘
```

---

## Step-by-Step: Creating the Pipeline

### Step 1: Create a New Pipeline

1. Navigate to your Fabric workspace
2. Click **+ New item**
3. Select **Data Pipeline**
4. Name it `Steel Manufacturing ETL`
5. Click **Create**

The pipeline canvas will open with an empty design surface.

### Step 2: Add Stage 1 Activities (Bronze)

Bronze Stage 1 has one top-level activity on the canvas:

1. **ForEach: Load_Bronze_Tables** — 6 parallel iterations, each with 5 sequential inner activities: watermark start → orphan cleanup → Copy Data → row stamping → watermark completion

> **Why watermark operations run inside the ForEach:** The `load_watermark` table lives in `steel_control_db`, a Fabric SQL Database that uses traditional row-level locking, so concurrent ForEach iterations can safely write to their own watermark rows without conflicts. However, Fabric Warehouse cannot perform cross-database DML (INSERT/UPDATE/DELETE) to a SQL Database — only cross-database SELECTs are supported. To bridge this gap, watermark writes are handled by **Script activities connected to `steel_control_db`** that call `dbo.sp_start_load` and `dbo.sp_complete_load`. These Script activities run inside the ForEach alongside the warehouse Stored Procedure activities (`bronze.sp_pre_load` and `bronze.sp_post_load`), which handle only local warehouse operations.

#### 2a. Add the ForEach Activity

1. Drag a **ForEach** activity onto the canvas
2. Name it `Load_Bronze_Tables`
3. This activity has no upstream dependencies — it runs first
4. In the **Settings** tab:
   - **Sequential**: Unchecked (enables parallel execution)
   - **Batch count**: `6` (all tables in parallel)
   - **Items**: Click **Add dynamic content** and enter:

```
@json('[{"schema":"bronze","table":"raw_production_runs","file":"production_runs.csv"},{"schema":"bronze","table":"raw_quality_inspections","file":"quality_inspections.csv"},{"schema":"bronze","table":"raw_equipment_sensors","file":"equipment_sensors.csv"},{"schema":"bronze","table":"raw_material_inventory","file":"material_inventory.csv"},{"schema":"bronze","table":"raw_defect_records","file":"defect_records.csv"},{"schema":"bronze","table":"raw_production_orders","file":"production_orders.csv"}]')
```

> **Important:** Fabric ForEach items require an *expression*, not a raw JSON literal. Wrapping in `@json(...)` tells the engine to parse it as an array. The `schema` and `table` are separate because Copy Data needs them as distinct destination fields.

#### 2b. Add Activities Inside the ForEach

Click the pencil icon on the ForEach activity to open the inner canvas, then add these five activities wired sequentially:

| Activity | Type | Connection | Procedure / Script | Parameters |
|----------|------|------------|-------------------|------------|
| Start_Watermark | Script | `steel_control_db` | `EXEC dbo.sp_start_load @layer='BRONZE', @table_name=..., @source_file=...` | Via inline SQL |
| Pre_Load | Stored Procedure | `steel_warehouse` | `bronze.sp_pre_load` | `@table_name` = `@{item().schema}.@{item().table}` |
| Copy_Bronze_Table | Copy Data | — | Source: Lakehouse, Dest: Warehouse | — |
| Post_Load | Stored Procedure | `steel_warehouse` | `bronze.sp_post_load` | `@table_name`, `@source_file` |
| Complete_Watermark | Script | `steel_control_db` | `EXEC dbo.sp_complete_load @table_name=..., @rows_inserted=...` | Via inline SQL |

**1. Start_Watermark** (Script Activity)

| Setting | Value |
|---------|-------|
| Name | `Start_Watermark` |
| Connection | `steel_control_db` |
| Type | Script |

Script activities let you run inline SQL against a connection. This activity connects to `steel_control_db` and runs:

```sql
EXEC dbo.sp_start_load
    @layer = 'BRONZE',
    @table_name = '@{item().schema}.@{item().table}',
    @source_file = '@{item().file}'
```

This marks any stuck STARTED watermark rows as FAILED and inserts a new STARTED watermark row for this table in `[steel_control_db].dbo.load_watermark`.

**2. Pre-Load SP** (Stored Procedure)

| Setting | Value |
|---------|-------|
| Name | `Pre_Load` |
| Connection | `steel_warehouse` |
| Stored procedure | `bronze.sp_pre_load` |
| `@table_name` | `@{item().schema}.@{item().table}` |

Wire `Start_Watermark` → `Pre_Load` with an **On Success** arrow. This SP cleans up orphaned rows from any previously failed load (DELETE WHERE `_loaded_at IS NULL`). Uses dynamic SQL so it works for any table. It does NOT touch the watermark table.

**3. Copy Data**

| Setting | Value |
|---------|-------|
| Name | `Copy_Bronze_Table` |
| Source data store | Workspace > Lakehouse > `steel_lakehouse` |
| Source root folder | Files |
| Source file path | `steel-manufacturing/@{item().file}` |
| Source file format | DelimitedText, comma, first row as header |
| Destination data store | Workspace > Data Warehouse > `steel_warehouse` |
| Destination schema | `@{item().schema}` |
| Destination table | `@{item().table}` |

On the **Mapping** tab, click **Import schemas** and verify column alignment. Wire `Pre_Load` → `Copy_Bronze_Table` with an **On Success** arrow.

**4. Post-Load SP** (Stored Procedure)

| Setting | Value |
|---------|-------|
| Name | `Post_Load` |
| Connection | `steel_warehouse` |
| Stored procedure | `bronze.sp_post_load` |
| `@table_name` | `@{item().schema}.@{item().table}` |
| `@source_file` | `@item().file` |

Wire `Copy_Bronze_Table` → `Post_Load` with an **On Success** arrow. This SP stamps `_loaded_at` and `_source_file` on newly loaded rows. Uses dynamic SQL so it works for any table. It does NOT touch the watermark table.

**5. Complete_Watermark** (Script Activity)

| Setting | Value |
|---------|-------|
| Name | `Complete_Watermark` |
| Connection | `steel_control_db` |
| Type | Script |

Wire `Post_Load` → `Complete_Watermark` with an **On Success** arrow. This Script activity connects to `steel_control_db` and runs:

```sql
EXEC dbo.sp_complete_load
    @table_name = '@{item().schema}.@{item().table}',
    @rows_inserted = @{activity('Copy_Bronze_Table').output.rowsCopied}
```

This marks the watermark entry from STARTED to COMPLETED and records the row count. The row count comes from the Copy Data activity output expression `@activity('Copy_Bronze_Table').output.rowsCopied`.

#### Bronze Table Configuration Reference

| `@item().schema` | `@item().table` | `@item().file` |
|-------------------|-----------------|----------------|
| `bronze` | `raw_production_runs` | `production_runs.csv` |
| `bronze` | `raw_quality_inspections` | `quality_inspections.csv` |
| `bronze` | `raw_equipment_sensors` | `equipment_sensors.csv` |
| `bronze` | `raw_material_inventory` | `material_inventory.csv` |
| `bronze` | `raw_defect_records` | `defect_records.csv` |
| `bronze` | `raw_production_orders` | `production_orders.csv` |

**Reference:** See [`src/sql/01-bronze/02_copy_into_bronze.sql`](../src/sql/01-bronze/02_copy_into_bronze.sql) for detailed column mappings.

### Step 3: Add Stage 2 Activities (Silver -- Stored Procedures)

1. Drag a **Stored Procedure** activity onto the canvas
2. Name it `Transform Silver - Production Runs`
3. In the **Settings** tab:
   - **Connection**: Select your `steel_warehouse`
   - **Stored procedure name**: `silver.sp_transform_production_runs`
4. Wire the **Load_Bronze_Tables** (ForEach) activity to this activity using an **On Success** condition

5. Add four more Stored Procedure activities:
   - `Transform Silver - Quality Inspections` -> `silver.sp_transform_quality_inspections`
   - `Transform Silver - Equipment Readings` -> `silver.sp_transform_equipment_readings`
   - `Transform Silver - Materials` -> `silver.sp_transform_materials`
   - `Transform Silver - Defects` -> `silver.sp_transform_defects`

6. Wire `Transform Silver - Production Runs` to each of the four remaining Silver activities using **On Success** conditions

### Step 4: Add Stage 3 Activities (Gold -- Stored Procedures)

**Dimension loads:**

1. Add five Stored Procedure activities:
   - `Load Dim Date` -> `gold.sp_load_dim_date`
   - `Load Dim Equipment` -> `gold.sp_load_dim_equipment`
   - `Load Dim Steel Grade` -> `gold.sp_load_dim_steel_grade`
   - `Load Dim Customer` -> `gold.sp_load_dim_customer`
   - `Load Dim Defect Type` -> `gold.sp_load_dim_defect_type`

2. Wire **all five** Silver Stored Procedure activities to each dimension activity using **On Success** conditions

**Fact loads:**

3. Add three Stored Procedure activities:
   - `Load Fact Production` -> `gold.sp_load_fact_production`
   - `Load Fact Quality` -> `gold.sp_load_fact_quality`
   - `Load Fact Defects` -> `gold.sp_load_fact_defects`

4. Wire **all five** dimension activities to each fact activity using **On Success** conditions

---

## Wiring Dependencies

Dependencies are created by dragging the colored arrow from one activity to another:

| Arrow Color | Condition | Use Case |
|-------------|-----------|----------|
| **Green** | On Success | The downstream activity runs only if the upstream succeeded |
| **Red** | On Failure | The downstream activity runs only if the upstream failed (for error handling) |
| **Blue** | On Completion | The downstream activity runs regardless of success or failure |

For this pipeline, use **On Success** (green) for all dependencies to ensure data quality at each stage.

---

## Testing the Pipeline

### Manual Trigger

1. Click **Run** in the pipeline toolbar
2. The pipeline will begin execution and show status indicators on each activity
3. Green checkmarks indicate success; red X marks indicate failure

### Monitoring Progress

1. Click on any running or completed activity to see its details
2. The **Output** tab shows duration and row counts
3. The **Error** tab shows failure messages if applicable

### Expected Timing

| Stage | Activities | Approximate Duration |
|-------|-----------|---------------------|
| Stage 1 (Bronze) | ForEach: 6 parallel (5 activities each: start watermark + pre-load + copy + post-load + complete watermark) | 1-3 minutes |
| Stage 2 (Silver) | 1 sequential + 4 parallel | 2-5 minutes |
| Stage 3 (Gold) | 5 parallel dims + 3 parallel facts | 1-3 minutes |
| **Total** | | **4-11 minutes** |

---

## Monitoring Pipeline Runs

After a run completes:

1. Navigate to your workspace
2. Click on the pipeline name
3. Select the **Run history** tab (or **Monitor** from the workspace)
4. You will see a list of all pipeline runs with status, start time, and duration
5. Click on any run to see the detailed activity-level view

---

## Error Handling Strategies

### Retry Policy

Each activity supports a retry policy:

1. Click on an activity
2. In the **General** tab, find **Retry**
3. Set **Retry count** (e.g., 2) and **Retry interval** (e.g., 30 seconds)

Recommended: Set retries on the Bronze Copy Data activities since transient network issues can occur.

### On-Failure Activities

You can add an alerting activity that runs when a critical activity fails:

1. Add a **Web** activity that calls a webhook (e.g., a Teams or Slack notification URL)
2. Wire the critical activity to the Web activity using the **On Failure** (red) arrow

### Common Failures and Fixes

| Failure | Likely Cause | Fix |
|---------|-------------|-----|
| Copy Data timeout | Large file + cold start | Retry, or split into smaller files |
| Stored procedure error | Schema mismatch or missing source table | Check that previous stage completed |
| Dimension load returns 0 rows | Silver tables empty | Verify Silver stage ran first |

---

## Scheduling the Pipeline

To run the pipeline automatically:

1. Open the pipeline
2. Click **Schedule** in the toolbar
3. Configure:
   - **Recurrence**: Daily, Weekly, or Custom
   - **Time**: Choose an off-peak window
   - **Time zone**: Set your local time zone
4. Click **Apply**

For this training, scheduling is optional. Manual triggers are sufficient for learning.

---

## Summary

You built a three-stage Fabric Data Pipeline that orchestrates the entire Bronze-Silver-Gold flow. Stage 1 uses a single **ForEach** activity to iterate over 6 Bronze table configurations in parallel — each iteration runs 5 sequential activities: a **Start_Watermark** Script activity (calls `dbo.sp_start_load` on `steel_control_db`), a **Pre_Load** warehouse SP (orphan cleanup only), a **Copy Data** (append CSV), a **Post_Load** warehouse SP (stamp `_loaded_at` and `_source_file` only), and a **Complete_Watermark** Script activity (calls `dbo.sp_complete_load` on `steel_control_db` with the row count from the Copy activity output). The watermark SPs live in `steel_control_db` because Fabric Warehouse does not support cross-database DML (INSERT/UPDATE/DELETE) to a SQL Database — only cross-database SELECTs are supported. Pipeline Script activities bridge the gap by connecting directly to `steel_control_db` to execute the watermark stored procedures, while warehouse SPs handle only local operations. The parameterized activities and ForEach pattern mean adding a new Bronze table requires only a new entry in the items array. Stage 2 runs Silver stored procedures with dependency management, and Stage 3 loads Gold dimensions before facts. The pipeline can be triggered manually, scheduled for recurring execution, and monitored through the Fabric portal.

### Dual-Connection Pattern

The pipeline uses two connections:

1. **`steel_warehouse`** — for warehouse Stored Procedure activities (`bronze.sp_pre_load`, `bronze.sp_post_load`, all Silver and Gold SPs) and Copy Data destinations.
2. **`steel_control_db`** — for Script activities that call watermark stored procedures (`dbo.sp_start_load`, `dbo.sp_complete_load`).

---

**Next Module:** [Module 9: Validation and Testing](09-validation-and-testing.md)
