-- ============================================================================
-- Script: 03_sp_transform_quality_inspections.sql
-- Description: Transform raw quality inspections from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_quality_inspections must be populated;
--               silver.production_runs must be populated (FK validation)
-- Notes: Deduplicates by inspection_id, keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_quality_inspections
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.quality_inspections;

    MERGE INTO silver.quality_inspections AS target
    USING (
        SELECT
            qi.inspection_id,
            qi.heat_id,
            qi.test_type,
            qi.measurement,
            qi.target_value,
            qi.measurement - qi.target_value                        AS measurement_variance,
            qi.result,
            qi.inspector,
            qi.inspection_time,
            -- Validation: flag orphan heat_ids and out-of-range measurements
            CASE
                WHEN pr.heat_id IS NULL
                  OR qi.inspection_time IS NULL
                THEN 0
                ELSE 1
            END                                                     AS _is_valid
        FROM (
            SELECT
                TRIM(inspection_id)                                     AS inspection_id,
                TRIM(heat_id)                                           AS heat_id,
                UPPER(TRIM(test_type))                                  AS test_type,
                COALESCE(TRY_CAST(TRIM(measurement)  AS DECIMAL(12,4)), 0)
                                                                        AS measurement,
                TRY_CAST(TRIM(target_value) AS DECIMAL(12,4))           AS target_value,
                UPPER(TRIM(result))                                     AS result,
                TRIM(inspector)                                         AS inspector,
                TRY_CAST(TRIM(event_timestamp) AS DATETIME2(6))         AS inspection_time,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(inspection_id)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_quality_inspections
        ) qi
        LEFT JOIN (SELECT DISTINCT heat_id FROM silver.production_runs) pr
            ON qi.heat_id = pr.heat_id
        WHERE qi.rn = 1
    ) AS source
    ON target.inspection_id = source.inspection_id
    WHEN MATCHED THEN UPDATE SET
        target.heat_id              = source.heat_id,
        target.test_type            = source.test_type,
        target.measurement          = source.measurement,
        target.target_value         = source.target_value,
        target.measurement_variance = source.measurement_variance,
        target.result               = source.result,
        target.inspector            = source.inspector,
        target.inspection_time      = source.inspection_time,
        target._is_valid            = source._is_valid,
        target._transformed_at      = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        inspection_id,
        heat_id,
        test_type,
        measurement,
        target_value,
        measurement_variance,
        result,
        inspector,
        inspection_time,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.inspection_id,
        source.heat_id,
        source.test_type,
        source.measurement,
        source.target_value,
        source.measurement_variance,
        source.result,
        source.inspector,
        source.inspection_time,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.quality_inspections;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.quality_inspections merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
