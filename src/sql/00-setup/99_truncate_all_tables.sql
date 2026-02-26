-- ============================================================================
-- Script: 99_truncate_all_tables.sql
-- Description: Truncate all tables across Bronze, Silver, and Gold layers
--              for a clean pipeline run. Run against steel_warehouse.
-- WARNING: This deletes ALL data. The Gold dimension "Unknown" members
--          (key = -1) will need to be re-inserted by re-running
--          01_create_gold_dimensions.sql or the dimension load SPs.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Gold - Facts (truncate first due to FK references to dimensions)
-- ---------------------------------------------------------------------------
TRUNCATE TABLE gold.fact_production;
GO
TRUNCATE TABLE gold.fact_quality;
GO
TRUNCATE TABLE gold.fact_defects;
GO

-- ---------------------------------------------------------------------------
-- Gold - Dimensions
-- ---------------------------------------------------------------------------
TRUNCATE TABLE gold.dim_date;
GO
TRUNCATE TABLE gold.dim_equipment;
GO
TRUNCATE TABLE gold.dim_steel_grade;
GO
TRUNCATE TABLE gold.dim_customer;
GO
TRUNCATE TABLE gold.dim_defect_type;
GO

-- ---------------------------------------------------------------------------
-- Re-insert Unknown members (key = -1) for dimension tables
-- ---------------------------------------------------------------------------
INSERT INTO gold.dim_date (date_key, full_date, day_of_week, day_name, day_of_month,
    day_of_year, week_of_year, month_number, month_name, quarter, year, is_weekend)
VALUES (-1, '1900-01-01', 0, 'Unknown', 0, 0, 0, 0, 'Unknown', 0, 0, 0);
GO

INSERT INTO gold.dim_equipment (equipment_key, equipment_id, equipment_type, equipment_category)
VALUES (-1, 'Unknown', 'Unknown', 'Unknown');
GO

INSERT INTO gold.dim_steel_grade (steel_grade_key, steel_grade, grade_family, grade_category)
VALUES (-1, 'Unknown', 'Unknown', 'Unknown');
GO

INSERT INTO gold.dim_customer (customer_key, customer_name, customer_segment)
VALUES (-1, 'Unknown', 'Unknown');
GO

INSERT INTO gold.dim_defect_type (defect_type_key, defect_type, defect_category)
VALUES (-1, 'Unknown', 'Unknown');
GO

-- ---------------------------------------------------------------------------
-- Silver
-- ---------------------------------------------------------------------------
TRUNCATE TABLE silver.production_runs;
GO
TRUNCATE TABLE silver.quality_inspections;
GO
TRUNCATE TABLE silver.equipment_readings;
GO
TRUNCATE TABLE silver.material_inventory;
GO
TRUNCATE TABLE silver.defect_records;
GO
TRUNCATE TABLE silver.production_orders;
GO

-- ---------------------------------------------------------------------------
-- Bronze
-- ---------------------------------------------------------------------------
TRUNCATE TABLE bronze.raw_production_runs;
GO
TRUNCATE TABLE bronze.raw_quality_inspections;
GO
TRUNCATE TABLE bronze.raw_equipment_sensors;
GO
TRUNCATE TABLE bronze.raw_material_inventory;
GO
TRUNCATE TABLE bronze.raw_defect_records;
GO
TRUNCATE TABLE bronze.raw_production_orders;
GO

PRINT 'All tables truncated. Unknown dimension members re-inserted.';
GO
