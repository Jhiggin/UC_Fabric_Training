-- ============================================================================
-- Script: 02_create_gold_facts.sql
-- Description: Create Gold layer fact tables for the star schema
-- Layer: Gold (Curated)
-- Notes: Fact tables reference dimension tables via foreign keys. All
--        dimension keys use COALESCE(..., -1) during load to map unmatched
--        rows to the "Unknown" member.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- fact_production - one row per heat / production run
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.fact_production;
GO

CREATE TABLE gold.fact_production (
    production_key       BIGINT NOT NULL,
    date_key             BIGINT               NOT NULL,
    equipment_key        BIGINT               NOT NULL,
    steel_grade_key      BIGINT               NOT NULL,
    heat_id              VARCHAR(20)       NOT NULL,
    start_time           DATETIME2(6),
    end_time             DATETIME2(6),
    duration_minutes     INT,
    target_temp_celsius  DECIMAL(7,2),
    actual_temp_celsius  DECIMAL(7,2),
    temp_variance_celsius DECIMAL(7,2),
    batch_weight_tons    DECIMAL(10,2),
    energy_kwh           DECIMAL(10,2),
    scrap_percentage     DECIMAL(5,2),
    energy_per_ton       DECIMAL(10,2)
);
GO
ALTER TABLE gold.fact_production ADD CONSTRAINT PK_fact_production PRIMARY KEY NONCLUSTERED (production_key) NOT ENFORCED;
GO

-- ---------------------------------------------------------------------------
-- fact_quality - one row per quality inspection
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.fact_quality;
GO

CREATE TABLE gold.fact_quality (
    quality_key          BIGINT NOT NULL,
    date_key             BIGINT NOT NULL,
    steel_grade_key      BIGINT NOT NULL,
    heat_id              VARCHAR(20),
    inspection_id        VARCHAR(20)       NOT NULL,
    test_type            VARCHAR(50),
    measurement          DECIMAL(12,4),
    target_value         DECIMAL(12,4),
    measurement_variance DECIMAL(12,4),
    result               VARCHAR(10),
    is_pass              BIT
);
GO
ALTER TABLE gold.fact_quality ADD CONSTRAINT PK_fact_quality PRIMARY KEY NONCLUSTERED (quality_key) NOT ENFORCED;
GO

-- ---------------------------------------------------------------------------
-- fact_defects - one row per defect record
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.fact_defects;
GO

CREATE TABLE gold.fact_defects (
    defect_key          BIGINT NOT NULL,
    date_key            BIGINT NOT NULL,
    steel_grade_key     BIGINT NOT NULL,
    defect_type_key     BIGINT NOT NULL,
    defect_id           VARCHAR(20)       NOT NULL,
    heat_id             VARCHAR(20),
    severity            VARCHAR(20),
    severity_rank       INT,
    location            VARCHAR(100)
);
GO
ALTER TABLE gold.fact_defects ADD CONSTRAINT PK_fact_defects PRIMARY KEY NONCLUSTERED (defect_key) NOT ENFORCED;
GO
