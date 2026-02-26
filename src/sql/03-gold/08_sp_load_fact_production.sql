-- ============================================================================
-- Script: 08_sp_load_fact_production.sql
-- Description: Stored procedure to load the production fact table
-- Layer: Gold (Curated)
-- Notes: Joins silver.production_runs to dimension tables. Uses COALESCE
--        with -1 to map unmatched dimension lookups to the Unknown member.
--        Only includes validated rows (_is_valid = 1). Uses UPDATE + INSERT
--        on heat_id for incremental loading.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_fact_production
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing fact rows
    UPDATE tgt
    SET tgt.date_key             = src.date_key,
        tgt.equipment_key        = src.equipment_key,
        tgt.steel_grade_key      = src.steel_grade_key,
        tgt.start_time           = src.start_time,
        tgt.end_time             = src.end_time,
        tgt.duration_minutes     = src.duration_minutes,
        tgt.target_temp_celsius  = src.target_temp_celsius,
        tgt.actual_temp_celsius  = src.actual_temp_celsius,
        tgt.temp_variance_celsius = src.temp_variance_celsius,
        tgt.batch_weight_tons    = src.batch_weight_tons,
        tgt.energy_kwh           = src.energy_kwh,
        tgt.scrap_percentage     = src.scrap_percentage,
        tgt.energy_per_ton       = src.energy_per_ton
    FROM gold.fact_production tgt
    INNER JOIN (
        SELECT
            COALESCE(dd.date_key, -1)           AS date_key,
            COALESCE(de.equipment_key, -1)      AS equipment_key,
            COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
            pr.heat_id,
            pr.start_time,
            pr.end_time,
            DATEDIFF(MINUTE, pr.start_time, pr.end_time) AS duration_minutes,
            pr.target_temp_celsius,
            pr.actual_temp_celsius,
            pr.actual_temp_celsius - pr.target_temp_celsius AS temp_variance_celsius,
            pr.batch_weight_tons,
            pr.energy_kwh,
            pr.scrap_percentage,
            pr.energy_kwh / NULLIF(pr.batch_weight_tons, 0) AS energy_per_ton
        FROM silver.production_runs pr
        LEFT JOIN gold.dim_date dd
            ON dd.date_key = CONVERT(INT, FORMAT(CAST(pr.start_time AS DATE), 'yyyyMMdd'))
        LEFT JOIN gold.dim_equipment de
            ON de.equipment_id = pr.furnace_id
        LEFT JOIN gold.dim_steel_grade dsg
            ON dsg.steel_grade = pr.steel_grade
        WHERE pr._is_valid = 1
    ) src ON tgt.heat_id = src.heat_id;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new fact rows with generated keys
    INSERT INTO gold.fact_production (production_key, date_key, equipment_key, steel_grade_key, heat_id,
            start_time, end_time, duration_minutes, target_temp_celsius, actual_temp_celsius,
            temp_variance_celsius, batch_weight_tons, energy_kwh, scrap_percentage, energy_per_ton)
    SELECT
        (SELECT ISNULL(MAX(production_key), 0) FROM gold.fact_production)
            + ROW_NUMBER() OVER (ORDER BY pr.heat_id),
        COALESCE(dd.date_key, -1)           AS date_key,
        COALESCE(de.equipment_key, -1)      AS equipment_key,
        COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
        pr.heat_id,
        pr.start_time,
        pr.end_time,
        DATEDIFF(MINUTE, pr.start_time, pr.end_time) AS duration_minutes,
        pr.target_temp_celsius,
        pr.actual_temp_celsius,
        pr.actual_temp_celsius - pr.target_temp_celsius AS temp_variance_celsius,
        pr.batch_weight_tons,
        pr.energy_kwh,
        pr.scrap_percentage,
        pr.energy_kwh / NULLIF(pr.batch_weight_tons, 0) AS energy_per_ton
    FROM silver.production_runs pr
    LEFT JOIN gold.dim_date dd
        ON dd.date_key = CONVERT(INT, FORMAT(CAST(pr.start_time AS DATE), 'yyyyMMdd'))
    LEFT JOIN gold.dim_equipment de
        ON de.equipment_id = pr.furnace_id
    LEFT JOIN gold.dim_steel_grade dsg
        ON dsg.steel_grade = pr.steel_grade
    WHERE pr._is_valid = 1
      AND NOT EXISTS (
          SELECT 1 FROM gold.fact_production f WHERE f.heat_id = pr.heat_id
      );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
