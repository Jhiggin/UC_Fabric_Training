# Module 7: Gold Layer -- Star Schema Analytics Model

## What You'll Learn

- What a star schema is and why it matters for analytics
- How each dimension and fact table is designed
- The "Unknown member" pattern for handling missing keys
- How to load dimensions and facts in the correct order
- How to validate the Gold layer

---

## What is a Star Schema?

A star schema organizes data into two types of tables:

- **Dimension tables** contain descriptive attributes (who, what, where, when)
- **Fact tables** contain measurements and metrics (how much, how many)

Fact tables sit at the center and reference dimensions through foreign keys, forming a star shape:

```
                    dim_date
                       │
                       │
 dim_equipment ──── fact_production ──── dim_steel_grade
                       │
                       │
                  (measures:
                   duration_minutes,
                   batch_weight_tons,
                   energy_kwh,
                   energy_per_ton)


                    dim_date
                       │
                       │
dim_steel_grade ──── fact_quality
                       │
                       │
                  (measures:
                   measurement,
                   target_value,
                   measurement_variance,
                   is_pass)


                    dim_date
                       │
                       │
dim_steel_grade ──── fact_defects ──── dim_defect_type
                       │
                       │
                  (measures:
                   severity_rank,
                   location)
```

### Why Star Schema?

| Benefit | Explanation |
|---------|-------------|
| **Query simplicity** | Analysts write straightforward joins rather than navigating complex relationships |
| **Performance** | BI tools (Power BI, Tableau) optimize for star schemas with predicate pushdown and aggregation |
| **Consistency** | Everyone uses the same definitions for "customer segment" or "steel grade family" |
| **Flexibility** | New dimensions can be added without restructuring fact tables |

---

## Dimension Tables

The Gold layer includes five dimension tables. Each is defined in [`src/sql/03-gold/01_create_gold_dimensions.sql`](../src/sql/03-gold/01_create_gold_dimensions.sql).

### dim_date

| Column | Type | Description |
|--------|------|-------------|
| `date_key` | INT | YYYYMMDD format (e.g., 20240115) |
| `full_date` | DATE | The actual date value |
| `day_of_week` | INT | 1=Sunday through 7=Saturday |
| `day_name` | VARCHAR(10) | Monday, Tuesday, etc. |
| `day_of_month` | INT | 1-31 |
| `day_of_year` | INT | 1-366 |
| `week_of_year` | INT | 1-53 |
| `month_number` | INT | 1-12 |
| `month_name` | VARCHAR(10) | January, February, etc. |
| `quarter` | INT | 1-4 |
| `year` | INT | 2024 |
| `is_weekend` | BIT | 1 for Saturday/Sunday |

**Loaded by:** [`gold.sp_load_dim_date`](../src/sql/03-gold/03_sp_load_dim_date.sql) -- generates one row per day for all of 2024.

### dim_equipment

| Column | Type | Description |
|--------|------|-------------|
| `equipment_key` | INT (IDENTITY) | Surrogate key |
| `equipment_id` | VARCHAR(20) | Business key (e.g., EAF-01, BOF-02, SEN-0042) |
| `equipment_type` | VARCHAR(50) | Derived: Electric Arc Furnace, Basic Oxygen Furnace, etc. |
| `equipment_category` | VARCHAR(50) | Derived: Furnace, Sensor, Casting, Other |

**Loaded by:** [`gold.sp_load_dim_equipment`](../src/sql/03-gold/04_sp_load_dim_equipment.sql) -- collects distinct equipment IDs from both `silver.equipment_readings` and `silver.production_runs` (furnace_id), then derives type and category from the ID prefix.

### dim_steel_grade

| Column | Type | Description |
|--------|------|-------------|
| `steel_grade_key` | INT (IDENTITY) | Surrogate key |
| `steel_grade` | VARCHAR(10) | Business key (e.g., 304L, A36, 4140) |
| `grade_family` | VARCHAR(50) | Derived: Austenitic Stainless, Carbon Steel, Alloy Steel, etc. |
| `grade_category` | VARCHAR(20) | Derived: Stainless, Carbon, Alloy |

**Loaded by:** [`gold.sp_load_dim_steel_grade`](../src/sql/03-gold/05_sp_load_dim_steel_grade.sql) -- extracts distinct grades from `silver.production_runs` and uses a `CASE` expression to classify each grade.

### dim_customer

| Column | Type | Description |
|--------|------|-------------|
| `customer_key` | INT (IDENTITY) | Surrogate key |
| `customer_name` | VARCHAR(100) | Business key (e.g., Contoso Automotive) |
| `customer_segment` | VARCHAR(50) | Derived: Automotive, Construction, Industrial, Marine, etc. |

**Loaded by:** [`gold.sp_load_dim_customer`](../src/sql/03-gold/06_sp_load_dim_customer.sql) -- extracts distinct customers from `silver.production_orders` and uses pattern matching (`LIKE`) to assign segments.

### dim_defect_type

| Column | Type | Description |
|--------|------|-------------|
| `defect_type_key` | INT (IDENTITY) | Surrogate key |
| `defect_type` | VARCHAR(50) | Business key (e.g., Surface Crack, Inclusion) |
| `defect_category` | VARCHAR(50) | Derived: Surface, Internal, Structural |

**Loaded by:** [`gold.sp_load_dim_defect_type`](../src/sql/03-gold/07_sp_load_dim_defect_type.sql) -- extracts distinct defect types from `silver.defect_records` and classifies into categories.

---

## The Unknown Member Pattern (Key = -1)

Every dimension table includes an "Unknown" member with a key of `-1`. This row is inserted when the dimension table is first created:

```sql
SET IDENTITY_INSERT gold.dim_equipment ON;
INSERT INTO gold.dim_equipment (equipment_key, equipment_id, equipment_type, equipment_category)
VALUES (-1, 'Unknown', 'Unknown', 'Unknown');
SET IDENTITY_INSERT gold.dim_equipment OFF;
```

When fact tables are loaded, `COALESCE(..., -1)` maps any unmatched dimension lookup to the Unknown member:

```sql
COALESCE(de.equipment_key, -1)  AS equipment_key
```

This approach ensures:
- Fact table foreign keys are never NULL
- BI tools can filter out Unknown members if desired
- The root cause of missing lookups can be investigated by querying facts where `equipment_key = -1`

---

## Fact Tables

The Gold layer includes three fact tables defined in [`src/sql/03-gold/02_create_gold_facts.sql`](../src/sql/03-gold/02_create_gold_facts.sql).

### fact_production

One row per heat (production run). Includes dimension keys and calculated measures.

| Column | Type | Source |
|--------|------|--------|
| `date_key` | INT | Derived from `start_time` via dim_date lookup |
| `equipment_key` | INT | Looked up from `furnace_id` via dim_equipment |
| `steel_grade_key` | INT | Looked up from `steel_grade` via dim_steel_grade |
| `heat_id` | VARCHAR(20) | Degenerate dimension (from silver.production_runs) |
| `duration_minutes` | INT | Calculated: `DATEDIFF(MINUTE, start_time, end_time)` |
| `batch_weight_tons` | DECIMAL(10,2) | From silver.production_runs |
| `energy_kwh` | DECIMAL(10,2) | From silver.production_runs |
| `scrap_percentage` | DECIMAL(5,2) | From silver.production_runs |
| `energy_per_ton` | DECIMAL(10,2) | Calculated: `energy_kwh / batch_weight_tons` |

**Loaded by:** [`gold.sp_load_fact_production`](../src/sql/03-gold/08_sp_load_fact_production.sql)

### fact_quality

One row per quality inspection. Links to date and steel grade dimensions.

| Column | Type | Source |
|--------|------|--------|
| `date_key` | INT | Derived from `inspection_time` |
| `steel_grade_key` | INT | Resolved via production_runs -> heat_id |
| `inspection_id` | VARCHAR(20) | Degenerate dimension |
| `test_type` | VARCHAR(50) | From silver.quality_inspections |
| `measurement` | DECIMAL(12,4) | From silver.quality_inspections |
| `target_value` | DECIMAL(12,4) | From silver.quality_inspections |
| `measurement_variance` | DECIMAL(12,4) | Calculated: `measurement - target_value` |
| `is_pass` | BIT | Derived: `CASE WHEN result = 'PASS' THEN 1 ELSE 0 END` |

**Loaded by:** [`gold.sp_load_fact_quality`](../src/sql/03-gold/09_sp_load_fact_quality.sql)

### fact_defects

One row per defect record. Links to date, steel grade, and defect type dimensions.

| Column | Type | Source |
|--------|------|--------|
| `date_key` | INT | Derived from `defect_time` |
| `steel_grade_key` | INT | Resolved via production_runs -> heat_id |
| `defect_type_key` | INT | Looked up from `defect_type` via dim_defect_type |
| `defect_id` | VARCHAR(20) | Degenerate dimension |
| `severity` | VARCHAR(20) | From silver.defect_records |
| `severity_rank` | INT | Ordinal ranking for severity |
| `location` | VARCHAR(100) | From silver.defect_records |

**Loaded by:** [`gold.sp_load_fact_defects`](../src/sql/03-gold/10_sp_load_fact_defects.sql)

---

## MERGE Pattern in Gold SPs

Gold stored procedures use the same MERGE approach as Silver, adapted for the star schema's dimension and fact tables.

### Dimensions: MERGE on Business Keys

Each dimension SP uses MERGE to match on the **business key** (the natural identifier from Silver). This ensures that surrogate keys (`IDENTITY` columns) remain stable across loads -- critical for fact table foreign key references.

```sql
MERGE gold.dim_equipment AS tgt
USING (
    SELECT DISTINCT equipment_id, ... FROM silver.equipment_readings ...
) AS src
ON tgt.equipment_id = src.equipment_id          -- business key match
WHEN MATCHED THEN UPDATE SET ...                 -- update derived attributes
WHEN NOT MATCHED THEN INSERT (...) VALUES (...); -- add new members
```

The Unknown member row (key = -1) is preserved because it is never matched by incoming Silver data.

### dim_date: IF NOT EXISTS Guard

The `sp_load_dim_date` procedure is special: it generates a fixed calendar for 2024 and only inserts rows if the table is empty. An `IF NOT EXISTS` guard prevents re-generating the calendar on subsequent runs:

```sql
IF NOT EXISTS (SELECT 1 FROM gold.dim_date WHERE date_key <> -1)
BEGIN
    -- Generate calendar rows for 2024
END
```

This is safe because calendar data does not change between loads.

### Facts: MERGE on Natural Keys

Fact SPs use MERGE to match on **degenerate dimension keys** (the natural identifiers carried into the fact table):

| Fact SP | Natural Key |
|---------|-------------|
| `sp_load_fact_production` | `heat_id` |
| `sp_load_fact_quality` | `inspection_id` |
| `sp_load_fact_defects` | `defect_id` |

This means re-running a fact load updates existing rows (e.g., if a Silver value changed) and inserts genuinely new records, without creating duplicates.

### Watermark Logging

Gold SPs do **not** write to the watermark table directly. Like Silver, Fabric Warehouse does not support cross-database DML to a SQL Database. Instead, the pipeline uses **Script activities connected to `steel_control_db`** after each Gold Stored Procedure activity. These Script activities call `dbo.sp_log_load` to record the load result with `layer = 'GOLD'`, including rows inserted, rows updated, and timing. This provides end-to-end load observability from Bronze through Gold.

---

## Execution Order: Dimensions Before Facts

Gold loading has a strict dependency order:

```
  ┌──────────────────────────────────────────────────────┐
  │           DIMENSIONS (can run in parallel)            │
  │  sp_load_dim_date                                     │
  │  sp_load_dim_equipment                                │
  │  sp_load_dim_steel_grade                              │
  │  sp_load_dim_customer                                 │
  │  sp_load_dim_defect_type                              │
  └──────────────────────┬───────────────────────────────┘
                         │ All dimensions must complete
                         ▼
  ┌──────────────────────────────────────────────────────┐
  │             FACTS (can run in parallel)               │
  │  sp_load_fact_production                              │
  │  sp_load_fact_quality                                 │
  │  sp_load_fact_defects                                 │
  └──────────────────────────────────────────────────────┘
```

Facts depend on dimensions because they perform lookups (`LEFT JOIN`) to resolve surrogate keys.

### Running Gold Layer Loading

```sql
-- Step 1: Create dimension and fact tables
-- Run: src/sql/03-gold/01_create_gold_dimensions.sql
-- Run: src/sql/03-gold/02_create_gold_facts.sql

-- Step 2: Create all stored procedures
-- Run files 03 through 10 in the 03-gold folder

-- Step 3: Load dimensions (any order)
EXEC gold.sp_load_dim_date;
EXEC gold.sp_load_dim_equipment;
EXEC gold.sp_load_dim_steel_grade;
EXEC gold.sp_load_dim_customer;
EXEC gold.sp_load_dim_defect_type;

-- Step 4: Load facts (any order, but only after all dimensions)
EXEC gold.sp_load_fact_production;
EXEC gold.sp_load_fact_quality;
EXEC gold.sp_load_fact_defects;
```

---

## Validating the Gold Layer

### Dimension Cardinality

```sql
SELECT 'dim_date'        AS dim, COUNT(*) AS row_count FROM gold.dim_date
UNION ALL
SELECT 'dim_equipment',         COUNT(*)               FROM gold.dim_equipment
UNION ALL
SELECT 'dim_steel_grade',       COUNT(*)               FROM gold.dim_steel_grade
UNION ALL
SELECT 'dim_customer',          COUNT(*)               FROM gold.dim_customer
UNION ALL
SELECT 'dim_defect_type',       COUNT(*)               FROM gold.dim_defect_type
ORDER BY dim;
```

Expected approximate counts:

| Dimension | Expected Count |
|-----------|---------------|
| dim_date | 367 (366 days + 1 unknown) |
| dim_equipment | ~19 (6 furnaces + ~12 sensor equipment + 1 unknown) |
| dim_steel_grade | 11 (10 grades + 1 unknown) |
| dim_customer | 11 (10 customers + 1 unknown) |
| dim_defect_type | 9 (8 types + 1 unknown) |

### Fact Row Counts

```sql
SELECT 'fact_production' AS fact_table, COUNT(*) AS row_count FROM gold.fact_production
UNION ALL
SELECT 'fact_quality',                  COUNT(*)              FROM gold.fact_quality
UNION ALL
SELECT 'fact_defects',                  COUNT(*)              FROM gold.fact_defects;
```

Fact row counts should be less than or equal to Silver counts because only valid rows (`_is_valid = 1`) are loaded.

### Referential Integrity Check

```sql
-- Check for fact rows pointing to non-existent dimension keys
SELECT 'fact_production - date' AS check_name, COUNT(*) AS orphans
FROM gold.fact_production fp
LEFT JOIN gold.dim_date dd ON dd.date_key = fp.date_key
WHERE dd.date_key IS NULL

UNION ALL

SELECT 'fact_production - equipment', COUNT(*)
FROM gold.fact_production fp
LEFT JOIN gold.dim_equipment de ON de.equipment_key = fp.equipment_key
WHERE de.equipment_key IS NULL

UNION ALL

SELECT 'fact_production - steel_grade', COUNT(*)
FROM gold.fact_production fp
LEFT JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key
WHERE dsg.steel_grade_key IS NULL;
```

All orphan counts should be **zero** because `COALESCE(..., -1)` maps unmatched keys to the Unknown member.

### Unknown Member Usage

```sql
-- How many fact rows mapped to the Unknown dimension member?
SELECT
    SUM(CASE WHEN date_key = -1 THEN 1 ELSE 0 END) AS unknown_dates,
    SUM(CASE WHEN equipment_key = -1 THEN 1 ELSE 0 END) AS unknown_equipment,
    SUM(CASE WHEN steel_grade_key = -1 THEN 1 ELSE 0 END) AS unknown_grades,
    COUNT(*) AS total_rows
FROM gold.fact_production;
```

A small number of Unknown mappings is expected and indicates dimension lookup gaps worth investigating.

---

## Benefits for BI Tools

With the star schema in place, Power BI can:

- **Auto-detect relationships** between fact and dimension tables
- **Create slicers** on date, equipment type, steel grade, and customer segment
- **Aggregate measures** like total production by quarter, defect rate by grade, or energy efficiency by furnace
- **Drill through** from summary to detail using the degenerate dimension keys (heat_id, inspection_id, defect_id)

---

## Summary

You built a star schema with five dimension tables and three fact tables. Dimensions are loaded from Silver data with derived classifications, and each includes an Unknown member for graceful handling of missing lookups. Fact tables join Silver data to dimension tables and include calculated measures like `energy_per_ton` and `is_pass`. The Gold layer is now ready for Power BI or any other BI tool.

---

**Next Module:** [Module 8: Pipeline Orchestration](08-pipeline-orchestration.md)
