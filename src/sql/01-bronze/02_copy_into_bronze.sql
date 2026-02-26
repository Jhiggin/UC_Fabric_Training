-- ============================================================================
-- Script: 02_copy_into_bronze.sql
-- Description: Bronze layer ingestion is handled by Data Pipeline Copy Data
--              activities rather than COPY INTO statements. This file documents
--              the mapping configuration for each table.
--
-- WHY COPY DATA ACTIVITY INSTEAD OF COPY INTO?
--   - The Copy Data activity in Fabric Data Pipelines provides a visual UI
--     for selecting source Lakehouse files and destination Warehouse tables.
--   - Authentication to OneLake is handled automatically (no ABFSS paths).
--   - Built-in monitoring, retry logic, and error handling.
--   - All 6 loads can run in parallel as separate activities in one pipeline.
--
-- HOW TO SET UP EACH COPY DATA ACTIVITY:
--   1. In your Fabric workspace, create a new Data Pipeline
--   2. Add a "Copy Data" activity for each CSV file
--   3. Configure the Source:
--      - Data store type: Workspace
--      - Workspace data store type: Lakehouse
--      - Lakehouse: <your-lakehouse>
--      - Root folder: Files
--      - File path: steel-manufacturing/<filename>.csv
--      - File format: DelimitedText
--      - Column delimiter: Comma (,)
--      - Row delimiter: Line feed (\n)
--      - First row as header: checked
--   4. Configure the Destination:
--      - Data store type: Workspace
--      - Workspace data store type: Data Warehouse
--      - Data Warehouse: <your-warehouse>
--      - Table: (select from list below)
--   5. On the Mapping tab, import schemas and verify column alignment
--
-- ============================================================================
-- COLUMN MAPPINGS PER TABLE
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Activity 1: production_runs.csv → bronze.raw_production_runs
-- ---------------------------------------------------------------------------
-- Source columns → Destination columns (all VARCHAR(500)):
--   heat_id              → heat_id
--   furnace_id           → furnace_id
--   start_time           → start_time
--   end_time             → end_time
--   steel_grade          → steel_grade
--   target_temp_celsius  → target_temp_celsius
--   actual_temp_celsius  → actual_temp_celsius
--   operator_id          → operator_id
--   shift                → shift
--   batch_weight_tons    → batch_weight_tons
--   energy_kwh           → energy_kwh
--   scrap_percentage     → scrap_percentage
--
-- Note: _loaded_at and _source_file are not populated by the Copy Data
-- activity. Use the post-load UPDATE below if needed.

-- ---------------------------------------------------------------------------
-- Activity 2: quality_inspections.csv → bronze.raw_quality_inspections
-- ---------------------------------------------------------------------------
--   inspection_id   → inspection_id
--   heat_id         → heat_id
--   test_type       → test_type
--   measurement     → measurement
--   target_value    → target_value
--   result          → result
--   inspector       → inspector
--   event_timestamp → event_timestamp

-- ---------------------------------------------------------------------------
-- Activity 3: equipment_sensors.csv → bronze.raw_equipment_sensors
-- ---------------------------------------------------------------------------
--   sensor_id       → sensor_id
--   equipment_id    → equipment_id
--   reading_time    → reading_time
--   temperature     → temperature
--   pressure        → pressure
--   vibration       → vibration
--   power_draw      → power_draw
--   coolant_flow    → coolant_flow
--   status          → status

-- ---------------------------------------------------------------------------
-- Activity 4: material_inventory.csv → bronze.raw_material_inventory
-- ---------------------------------------------------------------------------
--   material_id     → material_id
--   material_type   → material_type
--   quantity_kg     → quantity_kg
--   supplier        → supplier
--   received_date   → received_date
--   lot_number      → lot_number
--   grade           → grade
--   cost_per_kg     → cost_per_kg

-- ---------------------------------------------------------------------------
-- Activity 5: defect_records.csv → bronze.raw_defect_records
-- ---------------------------------------------------------------------------
--   defect_id       → defect_id
--   heat_id         → heat_id
--   defect_type     → defect_type
--   severity        → severity
--   location        → location
--   detected_by     → detected_by
--   event_timestamp → event_timestamp

-- ---------------------------------------------------------------------------
-- Activity 6: production_orders.csv → bronze.raw_production_orders
-- ---------------------------------------------------------------------------
--   order_id        → order_id
--   customer        → customer
--   product_type    → product_type
--   quantity_tons   → quantity_tons
--   order_date      → order_date
--   due_date        → due_date
--   priority        → priority
--   status          → status


-- ============================================================================
-- DEPRECATED: Post-load metadata update (manual approach)
-- ============================================================================
-- These UPDATE statements are now handled automatically by the parameterized
-- stored procedure bronze.sp_post_load (see 05_sp_post_load_stamp.sql).
-- The pipeline calls it once per table with @table_name and @source_file.
--
-- The SP also records watermark entries in dbo.load_watermark with row counts
-- and completion timestamps. Use the SP activity in your pipeline instead of
-- running these statements directly.
--
-- The statements below are retained for reference only.
-- ============================================================================

UPDATE bronze.raw_production_runs    SET _loaded_at = GETDATE(), _source_file = 'production_runs.csv'    WHERE _loaded_at IS NULL;
UPDATE bronze.raw_quality_inspections SET _loaded_at = GETDATE(), _source_file = 'quality_inspections.csv' WHERE _loaded_at IS NULL;
UPDATE bronze.raw_equipment_sensors  SET _loaded_at = GETDATE(), _source_file = 'equipment_sensors.csv'  WHERE _loaded_at IS NULL;
UPDATE bronze.raw_material_inventory SET _loaded_at = GETDATE(), _source_file = 'material_inventory.csv' WHERE _loaded_at IS NULL;
UPDATE bronze.raw_defect_records     SET _loaded_at = GETDATE(), _source_file = 'defect_records.csv'     WHERE _loaded_at IS NULL;
UPDATE bronze.raw_production_orders  SET _loaded_at = GETDATE(), _source_file = 'production_orders.csv'  WHERE _loaded_at IS NULL;
