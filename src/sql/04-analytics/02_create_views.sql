-- ============================================================================
-- Script: 02_create_views.sql
-- Description: Create reusable analytical views on the Gold star schema
-- Layer: Analytics
-- Notes: These views pre-join fact and dimension tables for simplified
--        querying and reporting in Power BI, notebooks, or ad-hoc analysis.
-- ============================================================================

-- -------------------------------------------------------------------------
-- vw_production_summary
-- Fact production fully joined with all relevant dimensions
-- -------------------------------------------------------------------------
DROP VIEW IF EXISTS gold.vw_production_summary;
GO

CREATE VIEW gold.vw_production_summary
AS
SELECT
    fp.production_key,
    dd.full_date,
    dd.day_name,
    dd.month_name,
    dd.quarter,
    dd.year,
    dd.is_weekend,
    de.equipment_id,
    de.equipment_type,
    de.equipment_category,
    dsg.steel_grade,
    dsg.grade_family,
    dsg.grade_category,
    fp.heat_id,
    fp.start_time,
    fp.end_time,
    fp.duration_minutes,
    fp.target_temp_celsius,
    fp.actual_temp_celsius,
    fp.temp_variance_celsius,
    fp.batch_weight_tons,
    fp.energy_kwh,
    fp.scrap_percentage,
    fp.energy_per_ton
FROM gold.fact_production fp
JOIN gold.dim_date dd           ON dd.date_key = fp.date_key
JOIN gold.dim_equipment de      ON de.equipment_key = fp.equipment_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fp.steel_grade_key;
GO

-- -------------------------------------------------------------------------
-- vw_quality_dashboard
-- Fact quality with dimensions and pass rate calculations
-- -------------------------------------------------------------------------
DROP VIEW IF EXISTS gold.vw_quality_dashboard;
GO

CREATE VIEW gold.vw_quality_dashboard
AS
SELECT
    fq.quality_key,
    dd.full_date,
    dd.month_name,
    dd.quarter,
    dd.year,
    dsg.steel_grade,
    dsg.grade_family,
    dsg.grade_category,
    fq.heat_id,
    fq.inspection_id,
    fq.test_type,
    fq.measurement,
    fq.target_value,
    fq.measurement_variance,
    fq.result,
    fq.is_pass
FROM gold.fact_quality fq
JOIN gold.dim_date dd           ON dd.date_key = fq.date_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fq.steel_grade_key;
GO

-- -------------------------------------------------------------------------
-- vw_defect_analysis
-- Fact defects with all dimensions for defect analysis
-- -------------------------------------------------------------------------
DROP VIEW IF EXISTS gold.vw_defect_analysis;
GO

CREATE VIEW gold.vw_defect_analysis
AS
SELECT
    fd.defect_key,
    dd.full_date,
    dd.month_name,
    dd.quarter,
    dd.year,
    dsg.steel_grade,
    dsg.grade_family,
    dsg.grade_category,
    ddt.defect_type,
    ddt.defect_category,
    fd.defect_id,
    fd.heat_id,
    fd.severity,
    fd.severity_rank,
    fd.location
FROM gold.fact_defects fd
JOIN gold.dim_date dd           ON dd.date_key = fd.date_key
JOIN gold.dim_steel_grade dsg   ON dsg.steel_grade_key = fd.steel_grade_key
JOIN gold.dim_defect_type ddt   ON ddt.defect_type_key = fd.defect_type_key;
GO

-- -------------------------------------------------------------------------
-- vw_daily_production_kpi
-- Daily aggregated KPIs for production monitoring dashboards
-- -------------------------------------------------------------------------
DROP VIEW IF EXISTS gold.vw_daily_production_kpi;
GO

CREATE VIEW gold.vw_daily_production_kpi
AS
SELECT
    dd.full_date,
    dd.day_name,
    dd.month_name,
    dd.quarter,
    dd.year,
    dd.is_weekend,
    COUNT(*)                            AS total_heats,
    SUM(fp.batch_weight_tons)           AS total_weight_tons,
    AVG(fp.batch_weight_tons)           AS avg_weight_tons,
    SUM(fp.energy_kwh)                  AS total_energy_kwh,
    AVG(fp.energy_per_ton)              AS avg_energy_per_ton,
    AVG(fp.scrap_percentage)            AS avg_scrap_pct,
    AVG(fp.duration_minutes)            AS avg_duration_minutes,
    AVG(fp.temp_variance_celsius)       AS avg_temp_variance
FROM gold.fact_production fp
JOIN gold.dim_date dd ON dd.date_key = fp.date_key
WHERE dd.date_key > 0
GROUP BY dd.full_date, dd.day_name, dd.month_name, dd.quarter, dd.year, dd.is_weekend;
GO
