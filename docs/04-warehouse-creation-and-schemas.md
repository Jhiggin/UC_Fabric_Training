# Module 4: Warehouse Creation and Schemas

## What You'll Learn

- Why schemas are important for organizing a data warehouse
- How to create the Bronze, Silver, and Gold schemas
- How to verify schemas in the Fabric UI
- How each schema maps to a layer of the medallion architecture
- How to create the `steel_control_db` SQL Database and the watermark table

---

## Why Schemas?

Schemas provide logical separation within a single database. Instead of prefixing every table name with its layer (`bronze_raw_production_runs`), schemas let you write cleaner, more intuitive SQL:

```sql
-- With schemas (clean)
SELECT * FROM bronze.raw_production_runs;
SELECT * FROM silver.production_runs;
SELECT * FROM gold.fact_production;

-- Without schemas (cluttered)
SELECT * FROM bronze_raw_production_runs;
SELECT * FROM silver_production_runs;
SELECT * FROM gold_fact_production;
```

### Benefits of Using Schemas

| Benefit | Explanation |
|---------|-------------|
| **Organization** | Tables are grouped by purpose -- you immediately know which layer a table belongs to |
| **Security** | In production you can grant `SELECT` on `gold` to analysts while restricting `bronze` and `silver` |
| **Naming clarity** | Table names stay short and descriptive (`production_runs` instead of `silver_production_runs`) |
| **Migration** | Layers can be moved or refactored independently |

---

## The Three Schemas

| Schema | Layer | Purpose |
|--------|-------|---------|
| `bronze` | Raw | Holds exact copies of source data as all-VARCHAR columns. No transformations. |
| `silver` | Cleansed | Typed, validated, and enriched data. Stored procedures handle the transformation logic. |
| `gold` | Curated | Star schema with dimension and fact tables optimized for analytical queries and Power BI. |

---

## Creating the Schemas

Open your Data Warehouse (`steel_warehouse`) in the Fabric portal and run the following script in the SQL editor.

**Script:** [`src/sql/00-setup/01_create_schemas.sql`](../src/sql/00-setup/01_create_schemas.sql)

```sql
CREATE SCHEMA bronze;
GO

CREATE SCHEMA silver;
GO

CREATE SCHEMA gold;
GO
```

> **Note:** In Fabric Data Warehouse, `CREATE SCHEMA` is a DDL statement that must be the only statement in its batch. The `GO` separator ensures each statement runs in its own batch.

---

## Verifying Schemas in the Fabric UI

After running the script:

1. In the Warehouse editor, expand the **Schemas** node in the left-hand object explorer
2. You should see three new schemas listed:
   - `bronze`
   - `silver`
   - `gold`
3. The default `dbo` schema will also be present in the Warehouse. You won't create objects there directly, but the SQL Database (`steel_control_db`) uses `dbo` for the watermark table (see below)

You can also verify with a query:

```sql
SELECT schema_name
FROM INFORMATION_SCHEMA.SCHEMATA
WHERE schema_name IN ('bronze', 'silver', 'gold')
ORDER BY schema_name;
```

Expected result:

| schema_name |
|-------------|
| bronze |
| gold |
| silver |

---

## Creating the SQL Database: `steel_control_db`

In addition to the Warehouse, you will create a **Fabric SQL Database** named `steel_control_db`. This database hosts the `dbo.load_watermark` table, which tracks load status across all pipeline layers (Bronze, Silver, and Gold).

### Why a Separate SQL Database?

The Fabric Warehouse uses **snapshot isolation**, which means concurrent writes to the same table from parallel pipeline activities can cause update conflicts. The Bronze pipeline runs six Copy Data activities in parallel inside a ForEach loop, and each iteration needs to read and write watermark rows. If the watermark table lived in the Warehouse, these parallel operations would conflict.

The Fabric SQL Database uses **row-level locking** (traditional SQL Server behavior), which allows multiple parallel operations to write to the same table without snapshot isolation conflicts. By hosting the watermark table in `steel_control_db`, concurrent ForEach iterations can safely update their own watermark rows.

### Creating `steel_control_db`

1. In the Fabric portal, navigate to your workspace
2. Click **+ New item** and select **SQL Database**
3. Name it `steel_control_db` and create it

### Creating the Watermark Table

Open the `steel_control_db` SQL editor and run the watermark table creation script.

**Script:** [`src/sql/00-setup/02_create_watermark_table.sql`](../src/sql/00-setup/02_create_watermark_table.sql)

The `dbo.load_watermark` table tracks:

| Column | Purpose |
|--------|---------|
| `layer` | Which medallion layer (`BRONZE`, `SILVER`, `GOLD`) |
| `table_name` | The table being loaded |
| `source_file` | The source file name (Bronze) or `NULL` (Silver/Gold) |
| `load_status` | `STARTED`, `COMPLETED`, or `FAILED` |
| `rows_inserted` | Row count after load |
| `rows_updated` | Updated row count (Silver/Gold MERGE operations) |
| `load_started_at` | When the load began |
| `load_completed_at` | When the load finished (or when marked FAILED) |

### Watermark Stored Procedures

After creating the watermark table, run the stored procedures script in the same `steel_control_db` SQL editor.

**Script:** [`src/sql/00-setup/03_create_watermark_sps.sql`](../src/sql/00-setup/03_create_watermark_sps.sql)

This creates three stored procedures in `steel_control_db` that handle all watermark writes:

| Stored Procedure | Purpose |
|------------------|---------|
| `dbo.sp_start_load` | Called before a table load begins. Marks any stuck STARTED rows as FAILED, then inserts a new STARTED row for the current load. |
| `dbo.sp_complete_load` | Called after a table load succeeds. Updates the STARTED row to COMPLETED with row counts and a completion timestamp. |
| `dbo.sp_log_load` | Single-step logging for Silver and Gold layers. Inserts a COMPLETED row with row counts in one call. |

These stored procedures live in `steel_control_db` because Fabric Warehouse does not support cross-database DML (see the next section). The pipeline calls them via **Script activities** connected to the SQL Database.

### Cross-Database References

Because the watermark table lives in `steel_control_db` rather than in the Warehouse, cross-database **reads** use three-part naming:

```sql
[steel_control_db].dbo.load_watermark
```

Cross-database `SELECT` queries from the Warehouse to the SQL Database work and are used by validation queries throughout the training. However, Fabric Warehouse does **not** support cross-database DML (`INSERT`, `UPDATE`, `DELETE`) to a SQL Database. Warehouse stored procedures cannot write to `steel_control_db` directly.

Instead, all watermark writes are handled by stored procedures that live **in** `steel_control_db` (`dbo.sp_start_load`, `dbo.sp_complete_load`, `dbo.sp_log_load`). The pipeline calls these via **Script activities** connected to `steel_control_db`, keeping the write operations within the SQL Database where they execute natively.

---

## Understanding the Schema Purposes

### Bronze Schema

The Bronze schema contains **raw ingestion tables** where every column is `VARCHAR(500)`. This design choice is deliberate:

- CSV data can contain anything -- bad dates, unexpected characters, mixed types
- By accepting everything as strings, you guarantee that ingestion never fails due to type conversion
- Data quality issues are preserved for inspection and debugging
- Metadata columns (`_loaded_at`, `_source_file`) track lineage

### Silver Schema

The Silver schema contains **cleansed tables** with proper data types and validation:

- `VARCHAR(500)` values are cast to `DATETIME2`, `DECIMAL`, `INT`, etc.
- Strings are standardized with `UPPER(TRIM())`
- Duplicates are removed with `ROW_NUMBER()` windowing
- Invalid rows are flagged with `_is_valid = 0` rather than deleted
- Derived columns add business value (`duration_minutes`, `temp_variance_celsius`)

### Gold Schema

The Gold schema contains the **star schema** for analytics:

- Dimension tables (`dim_date`, `dim_equipment`, `dim_steel_grade`, `dim_customer`, `dim_defect_type`) provide descriptive context
- Fact tables (`fact_production`, `fact_quality`, `fact_defects`) contain measures and foreign keys to dimensions
- An "Unknown" member (key = -1) in each dimension handles missing lookups gracefully

---

## Schema Permissions (Production Consideration)

In a production environment you would restrict access by schema. For example:

```sql
-- Analysts can only read from Gold
GRANT SELECT ON SCHEMA::gold TO [AnalystRole];

-- Data engineers can read/write Bronze and Silver
GRANT SELECT, INSERT, DELETE, EXECUTE ON SCHEMA::bronze TO [EngineerRole];
GRANT SELECT, INSERT, DELETE, EXECUTE ON SCHEMA::silver TO [EngineerRole];
```

For this training, permissions are not required since you are working in your own workspace. Keep this pattern in mind for real-world deployments.

---

## Summary

You created three schemas (`bronze`, `silver`, `gold`) that provide logical separation for each layer of the medallion architecture. You also created the `steel_control_db` SQL Database with the `dbo.load_watermark` table for cross-layer load tracking. The schemas are now ready to receive tables, which you will create starting in the next module.

---

**Next Module:** [Module 5: Bronze Layer Ingestion](05-bronze-layer-ingestion.md)
