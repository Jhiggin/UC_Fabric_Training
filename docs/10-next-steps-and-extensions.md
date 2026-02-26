# Module 10: Next Steps and Extensions

## What You'll Learn

- How to connect Power BI to your Gold layer
- How to implement incremental loads with MERGE
- How to add security, CI/CD, monitoring, and performance optimizations
- Where to continue learning about Microsoft Fabric

---

## Connecting Power BI

Your Gold star schema is designed for direct consumption by Power BI.

### Steps to Connect

1. Open **Power BI Desktop** (or Power BI in the Fabric portal)
2. Select **Get Data** > **Microsoft Fabric** > **Warehouses**
3. Choose your `steel_warehouse`
4. Select the Gold tables:
   - `gold.dim_date`
   - `gold.dim_equipment`
   - `gold.dim_steel_grade`
   - `gold.dim_customer`
   - `gold.dim_defect_type`
   - `gold.fact_production`
   - `gold.fact_quality`
   - `gold.fact_defects`
5. Power BI should auto-detect relationships based on key columns
6. Verify relationships in the **Model** view

### Suggested Visuals

| Report Page | Measures | Slicers |
|-------------|----------|---------|
| **Production Overview** | Total heats, avg batch weight, avg energy per ton | Date (month/quarter), steel grade, equipment type |
| **Quality Dashboard** | Pass rate (% is_pass), avg measurement variance | Date, test type, steel grade |
| **Defect Analysis** | Defect count, defect rate by grade, severity distribution | Date, defect type, defect category, severity |
| **Energy Efficiency** | Energy per ton trend, total energy by furnace | Date, equipment, steel grade |

### Filtering Out Unknown Members

In your DAX measures or Power BI filters, exclude the Unknown dimension member:

```
Production Count =
CALCULATE(
    COUNTROWS(fact_production),
    dim_steel_grade[steel_grade] <> "Unknown"
)
```

---

## Implementing Incremental Loads (MERGE Pattern)

The current pipeline uses a full-refresh approach (`TRUNCATE` + `INSERT`). For production systems with large data volumes, incremental loading is more efficient.

### The MERGE Pattern

```sql
MERGE INTO silver.production_runs AS target
USING (
    SELECT
        TRIM(heat_id) AS heat_id,
        -- ... transformation logic ...
    FROM bronze.raw_production_runs
    WHERE _loaded_at > @last_load_timestamp
) AS source
ON target.heat_id = source.heat_id
WHEN MATCHED THEN
    UPDATE SET
        target.steel_grade = source.steel_grade,
        target.actual_temp_celsius = source.actual_temp_celsius,
        -- ... other columns ...
        target._transformed_at = GETDATE()
WHEN NOT MATCHED THEN
    INSERT (heat_id, steel_grade, actual_temp_celsius, ...)
    VALUES (source.heat_id, source.steel_grade, source.actual_temp_celsius, ...);
```

### Key Considerations

- Track the last successful load timestamp in a control table or pipeline variable
- Use `_loaded_at` in Bronze as the watermark column
- MERGE handles both inserts (new rows) and updates (changed rows) in a single statement
- Test thoroughly -- MERGE can have subtle behavior with NULLs and multiple matches

---

## Adding Row-Level Security (RLS)

In production, different users may need to see only their relevant data.

### Example: Restrict by Customer Segment

```sql
-- Create a security predicate function
CREATE FUNCTION gold.fn_customer_security(@segment VARCHAR(50))
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
    SELECT 1 AS access
    WHERE @segment = SESSION_CONTEXT(N'user_segment')
       OR IS_MEMBER('DataWarehouseAdmin') = 1;

-- Apply the security policy
CREATE SECURITY POLICY gold.CustomerSegmentPolicy
ADD FILTER PREDICATE gold.fn_customer_security(customer_segment)
ON gold.dim_customer;
```

> **Note:** Fabric Data Warehouse supports RLS through standard T-SQL security predicates. Verify your Fabric capacity supports these features.

---

## Implementing CI/CD with Fabric Git Integration

Fabric supports Git integration for version-controlling workspace items.

### Steps to Enable

1. In your workspace, go to **Settings** > **Git integration**
2. Connect to an Azure DevOps or GitHub repository
3. Map workspace items to repository folders
4. Changes to SQL scripts, pipelines, and other items are tracked as commits

### Recommended Workflow

1. **Feature branch**: Make changes in a branch
2. **Pull request**: Review SQL and pipeline changes
3. **Merge to main**: Triggers deployment to the workspace
4. **Automated testing**: Run validation queries as part of CI

### Organizing SQL Scripts for CI/CD

The repository structure in this training already follows CI/CD best practices:
- Scripts are numbered for execution order
- Each script is idempotent (can be re-run safely)
- `CREATE OR ALTER PROCEDURE` avoids drop-and-recreate issues

---

## Adding Data Quality Monitoring

### Control Table Approach

Create a monitoring table that tracks key metrics after each pipeline run:

```sql
CREATE TABLE dbo.pipeline_run_log (
    run_id          INT IDENTITY(1,1),
    run_timestamp   DATETIME2 DEFAULT GETDATE(),
    layer           VARCHAR(10),
    table_name      VARCHAR(100),
    row_count       INT,
    invalid_count   INT,
    notes           VARCHAR(500)
);
```

Add INSERT statements at the end of each stored procedure to log metrics:

```sql
INSERT INTO dbo.pipeline_run_log (layer, table_name, row_count, invalid_count, notes)
SELECT 'silver', 'production_runs', COUNT(*),
    SUM(CASE WHEN _is_valid = 0 THEN 1 ELSE 0 END),
    'Transformation complete'
FROM silver.production_runs;
```

### Alerting

- Use a Fabric Data Pipeline **Web** activity to send alerts when invalid counts exceed thresholds
- Integrate with Microsoft Teams, Slack, or email via webhooks
- Set up Fabric monitoring alerts on pipeline failures

---

## Performance Optimization Tips

### Indexing

Fabric Data Warehouse supports certain index types. For frequently queried columns:

```sql
-- Useful for Gold fact table lookups
CREATE INDEX IX_fact_production_date ON gold.fact_production (date_key);
CREATE INDEX IX_fact_production_grade ON gold.fact_production (steel_grade_key);
```

### Statistics

Fabric auto-manages statistics in most cases, but you can manually update them:

```sql
UPDATE STATISTICS gold.fact_production;
```

### Query Performance

- Filter on dimension keys rather than dimension attributes when possible
- Use `WHERE _is_valid = 1` early in Silver queries to reduce processing
- Avoid `SELECT *` -- specify only needed columns
- Use `TOP` or pagination for large result sets during development

### Data Partitioning

For tables with millions of rows, consider partitioning by date:
- Use `date_key` as the partition column for fact tables
- This enables partition pruning when queries filter by date range

---

## Real-Time Data with Fabric Eventstreams

For scenarios requiring near-real-time sensor data:

1. Create an **Eventstream** in your Fabric workspace
2. Connect IoT devices or simulators as event sources
3. Route events to the Lakehouse or directly to the warehouse
4. Create a real-time layer alongside the batch medallion architecture

This extends the training scenario to handle streaming equipment sensor data instead of batch CSV uploads.

---

## Building a Semantic Model

A Fabric semantic model (formerly Power BI dataset) provides a shared layer between the warehouse and multiple reports:

1. In your workspace, create a **Semantic Model**
2. Add the Gold tables as sources
3. Define measures (DAX):
   - `Total Heats = COUNTROWS(fact_production)`
   - `Avg Energy Per Ton = AVERAGE(fact_production[energy_per_ton])`
   - `Defect Rate = DIVIDE(COUNTROWS(fact_defects), COUNTROWS(fact_production))`
   - `Pass Rate = DIVIDE(SUM(fact_quality[is_pass]), COUNTROWS(fact_quality))`
4. Publish and share with report builders

---

## Advanced Topics

### Slowly Changing Dimensions (SCD)

The current dimension loads use a full-refresh approach (delete + insert). For production, you may want to track historical changes:

- **Type 1 (Overwrite)**: Current approach -- always reflects the latest value
- **Type 2 (History)**: Add `valid_from`, `valid_to`, and `is_current` columns to track changes over time
- **Type 3 (Previous value)**: Add a `previous_value` column for the most recent change

### Snapshot Facts

For tracking inventory levels or order status over time, create snapshot fact tables that capture the state at regular intervals:

```sql
CREATE TABLE gold.fact_inventory_snapshot (
    snapshot_date_key  INT,
    material_key       INT,
    quantity_kg        DECIMAL(12,2),
    cost_per_kg        DECIMAL(8,2)
);
```

Load a new snapshot daily to enable trend analysis.

---

## Additional Learning Resources

### Microsoft Learn

- [Get started with Microsoft Fabric](https://learn.microsoft.com/en-us/fabric/get-started/)
- [Fabric Data Warehouse documentation](https://learn.microsoft.com/en-us/fabric/data-warehouse/)
- [Fabric Data Pipelines - Copy Data](https://learn.microsoft.com/en-us/fabric/data-factory/copy-data-activity)
- [Fabric Data Pipelines](https://learn.microsoft.com/en-us/fabric/data-factory/)

### Community

- [Microsoft Fabric Community](https://community.fabric.microsoft.com/)
- [Fabric Ideas (feature requests)](https://ideas.fabric.microsoft.com/)

### Related Technologies

- [Delta Lake](https://delta.io/) -- the underlying storage format
- [Star Schema design patterns](https://learn.microsoft.com/en-us/power-bi/guidance/star-schema)
- [Medallion Architecture (Databricks)](https://www.databricks.com/glossary/medallion-architecture) -- original concept

---

## Summary

You have completed the full training. Starting from raw CSV files, you built a three-layer data warehouse in Microsoft Fabric with Bronze ingestion, Silver transformation, and Gold star schema modeling, all orchestrated by a Data Pipeline.

From here you can extend the solution with Power BI dashboards, incremental loads, row-level security, CI/CD with Git integration, real-time streaming, and advanced dimensional modeling. The patterns you learned -- Copy Data pipeline activities, stored procedure transformations, star schema design, and pipeline orchestration -- are the foundation for any Fabric data warehouse project.

---

**Back to:** [README](../README.md)
