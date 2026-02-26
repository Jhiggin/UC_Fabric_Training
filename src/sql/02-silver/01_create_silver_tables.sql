-- ============================================================================
-- Script: 01_create_silver_tables.sql
-- Description: Create Silver layer tables with proper data types, constraints,
--              and audit columns for cleansed/transformed data
-- Layer: Silver (Cleansed)
-- Notes: Silver tables include surrogate keys (IDENTITY), derived columns,
--        and an _is_valid flag for soft validation (no hard deletes).
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Production Runs - typed and enriched with derived metrics
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.production_runs;
GO

CREATE TABLE silver.production_runs (
    production_run_key   BIGINT IDENTITY,
    heat_id              VARCHAR(20)   NOT NULL,
    furnace_id           VARCHAR(10)   NOT NULL,
    start_time           DATETIME2(6)     NOT NULL,
    end_time             DATETIME2(6)     NOT NULL,
    steel_grade          VARCHAR(10)   NOT NULL,
    target_temp_celsius  DECIMAL(7,2)  NOT NULL,
    actual_temp_celsius  DECIMAL(7,2)  NOT NULL,
    temp_variance_celsius DECIMAL(7,2),
    operator_id          VARCHAR(20)   NOT NULL,
    shift                VARCHAR(10)   NOT NULL,
    batch_weight_tons    DECIMAL(10,2) NOT NULL,
    energy_kwh           DECIMAL(10,2),
    scrap_percentage     DECIMAL(5,2),
    duration_minutes     INT,
    _is_valid            BIT           NOT NULL,
    _transformed_at      DATETIME2(6)     NULL
);
GO

-- ---------------------------------------------------------------------------
-- Quality Inspections - typed with measurement variance
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.quality_inspections;
GO

CREATE TABLE silver.quality_inspections (
    inspection_key       BIGINT IDENTITY,
    inspection_id        VARCHAR(20)   NOT NULL,
    heat_id              VARCHAR(20)   NOT NULL,
    test_type            VARCHAR(50)   NOT NULL,
    measurement          DECIMAL(12,4),
    target_value         DECIMAL(12,4),
    measurement_variance DECIMAL(12,4),
    result               VARCHAR(10)   NOT NULL,
    inspector            VARCHAR(50)   NOT NULL,
    inspection_time      DATETIME2(6)     NOT NULL,
    _is_valid            BIT           NOT NULL,
    _transformed_at      DATETIME2(6)     NULL
);
GO

-- ---------------------------------------------------------------------------
-- Equipment Readings - deduplicated and validated sensor data
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.equipment_readings;
GO

CREATE TABLE silver.equipment_readings (
    reading_key     BIGINT IDENTITY,
    sensor_id       VARCHAR(20)  NOT NULL,
    equipment_id    VARCHAR(20)  NOT NULL,
    reading_time    DATETIME2(6)    NOT NULL,
    temperature     DECIMAL(8,2),
    pressure        DECIMAL(8,2),
    vibration       DECIMAL(8,2),
    power_draw      DECIMAL(8,2),
    coolant_flow    DECIMAL(8,2),
    status          VARCHAR(20)  NOT NULL,
    _is_valid       BIT          NOT NULL,
    _transformed_at DATETIME2(6)    NULL
);
GO

-- ---------------------------------------------------------------------------
-- Material Inventory - cleaned supplier and material data
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.material_inventory;
GO

CREATE TABLE silver.material_inventory (
    material_key    BIGINT IDENTITY,
    material_id     VARCHAR(20)   NOT NULL,
    material_type   VARCHAR(50)   NOT NULL,
    quantity_kg     DECIMAL(12,2) NOT NULL,
    supplier        VARCHAR(100)  NOT NULL,
    received_date   DATE          NOT NULL,
    lot_number      VARCHAR(30)   NOT NULL,
    grade           VARCHAR(20)   NOT NULL,
    cost_per_kg     DECIMAL(8,2),
    _is_valid       BIT           NOT NULL,
    _transformed_at DATETIME2(6)     NULL
);
GO

-- ---------------------------------------------------------------------------
-- Defect Records - enriched with severity ranking
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.defect_records;
GO

CREATE TABLE silver.defect_records (
    defect_key      BIGINT IDENTITY,
    defect_id       VARCHAR(20)  NOT NULL,
    heat_id         VARCHAR(20)  NOT NULL,
    defect_type     VARCHAR(50)  NOT NULL,
    severity        VARCHAR(20)  NOT NULL,
    severity_rank   INT,
    location        VARCHAR(100),
    detected_by     VARCHAR(50)  NOT NULL,
    defect_time     DATETIME2(6)    NOT NULL,
    _is_valid       BIT          NOT NULL,
    _transformed_at DATETIME2(6)    NULL
);
GO

-- ---------------------------------------------------------------------------
-- Production Orders - with derived lead time
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.production_orders;
GO

CREATE TABLE silver.production_orders (
    order_key       BIGINT IDENTITY,
    order_id        VARCHAR(20)   NOT NULL,
    customer        VARCHAR(100)  NOT NULL,
    product_type    VARCHAR(50)   NOT NULL,
    quantity_tons   DECIMAL(10,2) NOT NULL,
    order_date      DATE          NOT NULL,
    due_date        DATE          NOT NULL,
    lead_time_days  INT,
    priority        VARCHAR(10)   NOT NULL,
    status          VARCHAR(20)   NOT NULL,
    _is_valid       BIT           NOT NULL,
    _transformed_at DATETIME2(6)     NULL
);
GO
