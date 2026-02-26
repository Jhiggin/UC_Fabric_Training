-- ============================================================================
-- Script: 01_create_bronze_tables.sql
-- Description: Create Bronze layer tables for raw data ingestion
-- Layer: Bronze (Raw)
-- Notes: All columns are VARCHAR(500) to accept any raw data without
--        type conversion errors during initial load. Data typing
--        happens in the Silver layer transformations.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Production Runs - core manufacturing batch records
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_production_runs;
GO

CREATE TABLE bronze.raw_production_runs (
    heat_id              VARCHAR(500),
    furnace_id           VARCHAR(500),
    start_time           VARCHAR(500),
    end_time             VARCHAR(500),
    steel_grade          VARCHAR(500),
    target_temp_celsius  VARCHAR(500),
    actual_temp_celsius  VARCHAR(500),
    operator_id          VARCHAR(500),
    shift                VARCHAR(500),
    batch_weight_tons    VARCHAR(500),
    energy_kwh           VARCHAR(500),
    scrap_percentage     VARCHAR(500),
    _loaded_at           DATETIME2(6),
    _source_file         VARCHAR(500)
);
GO

-- ---------------------------------------------------------------------------
-- Quality Inspections - test results per heat
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_quality_inspections;
GO

CREATE TABLE bronze.raw_quality_inspections (
    inspection_id   VARCHAR(500),
    heat_id         VARCHAR(500),
    test_type       VARCHAR(500),
    measurement     VARCHAR(500),
    target_value    VARCHAR(500),
    result          VARCHAR(500),
    inspector       VARCHAR(500),
    event_timestamp VARCHAR(500),
    _loaded_at      DATETIME2(6),
    _source_file    VARCHAR(500)
);
GO

-- ---------------------------------------------------------------------------
-- Equipment Sensors - real-time sensor readings from furnaces and machinery
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_equipment_sensors;
GO

CREATE TABLE bronze.raw_equipment_sensors (
    sensor_id       VARCHAR(500),
    equipment_id    VARCHAR(500),
    reading_time    VARCHAR(500),
    temperature     VARCHAR(500),
    pressure        VARCHAR(500),
    vibration       VARCHAR(500),
    power_draw      VARCHAR(500),
    coolant_flow    VARCHAR(500),
    status          VARCHAR(500),
    _loaded_at      DATETIME2(6),
    _source_file    VARCHAR(500)
);
GO

-- ---------------------------------------------------------------------------
-- Material Inventory - raw material stock and supplier records
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_material_inventory;
GO

CREATE TABLE bronze.raw_material_inventory (
    material_id     VARCHAR(500),
    material_type   VARCHAR(500),
    quantity_kg     VARCHAR(500),
    supplier        VARCHAR(500),
    received_date   VARCHAR(500),
    lot_number      VARCHAR(500),
    grade           VARCHAR(500),
    cost_per_kg     VARCHAR(500),
    _loaded_at      DATETIME2(6),
    _source_file    VARCHAR(500)
);
GO

-- ---------------------------------------------------------------------------
-- Defect Records - quality defects detected during or after production
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_defect_records;
GO

CREATE TABLE bronze.raw_defect_records (
    defect_id       VARCHAR(500),
    heat_id         VARCHAR(500),
    defect_type     VARCHAR(500),
    severity        VARCHAR(500),
    location        VARCHAR(500),
    detected_by     VARCHAR(500),
    event_timestamp VARCHAR(500),
    _loaded_at      DATETIME2(6),
    _source_file    VARCHAR(500)
);
GO

-- ---------------------------------------------------------------------------
-- Production Orders - customer orders driving production scheduling
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.raw_production_orders;
GO

CREATE TABLE bronze.raw_production_orders (
    order_id        VARCHAR(500),
    customer        VARCHAR(500),
    product_type    VARCHAR(500),
    quantity_tons   VARCHAR(500),
    order_date      VARCHAR(500),
    due_date        VARCHAR(500),
    priority        VARCHAR(500),
    status          VARCHAR(500),
    _loaded_at      DATETIME2(6),
    _source_file    VARCHAR(500)
);
GO
