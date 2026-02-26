-- ============================================================================
-- Script: 01_create_gold_dimensions.sql
-- Description: Create Gold layer dimension tables for the star schema
-- Layer: Gold (Curated)
-- Notes: Each dimension includes an "Unknown" member (key = -1) for handling
--        missing or unmatched foreign keys from fact tables.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- dim_date - calendar dimension (one row per day)
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.dim_date;
GO

CREATE TABLE gold.dim_date (
    date_key        INT          NOT NULL,
    full_date       DATE         NOT NULL,
    day_of_week     INT,
    day_name        VARCHAR(10),
    day_of_month    INT,
    day_of_year     INT,
    week_of_year    INT,
    month_number    INT,
    month_name      VARCHAR(10),
    quarter         INT,
    year            INT,
    is_weekend      BIT
);
GO
ALTER TABLE gold.dim_date ADD CONSTRAINT PK_dim_date PRIMARY KEY NONCLUSTERED (date_key) NOT ENFORCED;
GO

-- Insert unknown member
INSERT INTO gold.dim_date (date_key, full_date, day_of_week, day_name, day_of_month,
    day_of_year, week_of_year, month_number, month_name, quarter, year, is_weekend)
VALUES (-1, '1900-01-01', 0, 'Unknown', 0, 0, 0, 0, 'Unknown', 0, 0, 0);
GO

-- ---------------------------------------------------------------------------
-- dim_equipment - furnaces, sensors, and other equipment
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.dim_equipment;
GO

CREATE TABLE gold.dim_equipment (
    equipment_key       BIGINT            NOT NULL,
    equipment_id        VARCHAR(20)       NOT NULL,
    equipment_type      VARCHAR(50),
    equipment_category  VARCHAR(50)
);
GO
ALTER TABLE gold.dim_equipment ADD CONSTRAINT PK_dim_equipment PRIMARY KEY NONCLUSTERED (equipment_key) NOT ENFORCED;
GO

-- Insert unknown member
INSERT INTO gold.dim_equipment (equipment_key, equipment_id, equipment_type, equipment_category)
VALUES (-1, 'Unknown', 'Unknown', 'Unknown');
GO

-- ---------------------------------------------------------------------------
-- dim_steel_grade - steel grade classifications
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.dim_steel_grade;
GO

CREATE TABLE gold.dim_steel_grade (
    steel_grade_key  BIGINT            NOT NULL,
    steel_grade      VARCHAR(10)       NOT NULL,
    grade_family     VARCHAR(50),
    grade_category   VARCHAR(20)
);
GO
ALTER TABLE gold.dim_steel_grade ADD CONSTRAINT PK_dim_steel_grade PRIMARY KEY NONCLUSTERED (steel_grade_key) NOT ENFORCED;
GO

-- Insert unknown member
INSERT INTO gold.dim_steel_grade (steel_grade_key, steel_grade, grade_family, grade_category)
VALUES (-1, 'Unknown', 'Unknown', 'Unknown');
GO

-- ---------------------------------------------------------------------------
-- dim_customer - customers placing production orders
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.dim_customer;
GO

CREATE TABLE gold.dim_customer (
    customer_key      BIGINT            NOT NULL,
    customer_name     VARCHAR(100)      NOT NULL,
    customer_segment  VARCHAR(50)
);
GO
ALTER TABLE gold.dim_customer ADD CONSTRAINT PK_dim_customer PRIMARY KEY NONCLUSTERED (customer_key) NOT ENFORCED;
GO

-- Insert unknown member
INSERT INTO gold.dim_customer (customer_key, customer_name, customer_segment)
VALUES (-1, 'Unknown', 'Unknown');
GO

-- ---------------------------------------------------------------------------
-- dim_defect_type - defect classifications
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS gold.dim_defect_type;
GO

CREATE TABLE gold.dim_defect_type (
    defect_type_key   BIGINT            NOT NULL,
    defect_type       VARCHAR(50)       NOT NULL,
    defect_category   VARCHAR(50)
);
GO
ALTER TABLE gold.dim_defect_type ADD CONSTRAINT PK_dim_defect_type PRIMARY KEY NONCLUSTERED (defect_type_key) NOT ENFORCED;
GO

-- Insert unknown member
INSERT INTO gold.dim_defect_type (defect_type_key, defect_type, defect_category)
VALUES (-1, 'Unknown', 'Unknown');
GO
