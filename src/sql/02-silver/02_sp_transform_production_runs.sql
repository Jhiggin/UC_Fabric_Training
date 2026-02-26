-- ============================================================================
-- Script: 02_sp_transform_production_runs.sql
-- Description: Transform raw production runs from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_production_runs must be populated
-- Notes: Deduplicates by heat_id, keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_production_runs
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.production_runs;

    MERGE INTO silver.production_runs AS target
    USING (
        SELECT
            heat_id,
            furnace_id,
            start_time,
            end_time,
            steel_grade,
            target_temp_celsius,
            actual_temp_celsius,
            actual_temp_celsius - target_temp_celsius                AS temp_variance_celsius,
            operator_id,
            shift,
            batch_weight_tons,
            energy_kwh,
            scrap_percentage,
            DATEDIFF(MINUTE, start_time, end_time)                  AS duration_minutes,
            -- Validation: flag rows with out-of-range values
            CASE
                WHEN actual_temp_celsius < 0
                  OR actual_temp_celsius > 2500
                  OR batch_weight_tons <= 0
                  OR start_time IS NULL
                  OR end_time IS NULL
                THEN 0
                ELSE 1
            END                                                     AS _is_valid
        FROM (
            SELECT
                TRIM(heat_id)                                           AS heat_id,
                TRIM(furnace_id)                                        AS furnace_id,
                TRY_CAST(TRIM(start_time) AS DATETIME2(6))              AS start_time,
                TRY_CAST(TRIM(end_time)   AS DATETIME2(6))              AS end_time,
                UPPER(TRIM(steel_grade))                                AS steel_grade,
                TRY_CAST(TRIM(target_temp_celsius) AS DECIMAL(7,2))     AS target_temp_celsius,
                TRY_CAST(TRIM(actual_temp_celsius) AS DECIMAL(7,2))     AS actual_temp_celsius,
                TRIM(operator_id)                                       AS operator_id,
                UPPER(TRIM(shift))                                      AS shift,
                TRY_CAST(TRIM(batch_weight_tons) AS DECIMAL(10,2))      AS batch_weight_tons,
                COALESCE(TRY_CAST(TRIM(energy_kwh) AS DECIMAL(10,2)), 0)
                                                                        AS energy_kwh,
                COALESCE(TRY_CAST(TRIM(scrap_percentage) AS DECIMAL(5,2)), 0)
                                                                        AS scrap_percentage,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(heat_id)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_production_runs
        ) deduped
        WHERE rn = 1
    ) AS source
    ON target.heat_id = source.heat_id
    WHEN MATCHED THEN UPDATE SET
        target.furnace_id            = source.furnace_id,
        target.start_time            = source.start_time,
        target.end_time              = source.end_time,
        target.steel_grade           = source.steel_grade,
        target.target_temp_celsius   = source.target_temp_celsius,
        target.actual_temp_celsius   = source.actual_temp_celsius,
        target.temp_variance_celsius = source.temp_variance_celsius,
        target.operator_id           = source.operator_id,
        target.shift                 = source.shift,
        target.batch_weight_tons     = source.batch_weight_tons,
        target.energy_kwh            = source.energy_kwh,
        target.scrap_percentage      = source.scrap_percentage,
        target.duration_minutes      = source.duration_minutes,
        target._is_valid             = source._is_valid,
        target._transformed_at       = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        heat_id,
        furnace_id,
        start_time,
        end_time,
        steel_grade,
        target_temp_celsius,
        actual_temp_celsius,
        temp_variance_celsius,
        operator_id,
        shift,
        batch_weight_tons,
        energy_kwh,
        scrap_percentage,
        duration_minutes,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.heat_id,
        source.furnace_id,
        source.start_time,
        source.end_time,
        source.steel_grade,
        source.target_temp_celsius,
        source.actual_temp_celsius,
        source.temp_variance_celsius,
        source.operator_id,
        source.shift,
        source.batch_weight_tons,
        source.energy_kwh,
        source.scrap_percentage,
        source.duration_minutes,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.production_runs;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.production_runs merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
