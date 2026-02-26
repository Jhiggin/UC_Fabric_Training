-- ============================================================================
-- Script: 06_sp_transform_defects.sql
-- Description: Transform raw defect records from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_defect_records must be populated;
--               silver.production_runs must be populated (FK validation)
-- Notes: Deduplicates by defect_id, keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_defects
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.defect_records;

    MERGE INTO silver.defect_records AS target
    USING (
        SELECT
            d.defect_id,
            d.heat_id,
            d.defect_type,
            d.severity,
            CASE d.severity
                WHEN 'CRITICAL' THEN 4
                WHEN 'MAJOR'    THEN 3
                WHEN 'MODERATE' THEN 2
                WHEN 'MINOR'    THEN 1
                ELSE NULL
            END                                                     AS severity_rank,
            d.location,
            d.detected_by,
            d.defect_time,
            -- Validation: flag orphan heat_ids and unparseable timestamps
            CASE
                WHEN pr.heat_id IS NULL
                  OR d.defect_time IS NULL
                THEN 0
                ELSE 1
            END                                                     AS _is_valid
        FROM (
            SELECT
                TRIM(defect_id)                                         AS defect_id,
                TRIM(heat_id)                                           AS heat_id,
                UPPER(TRIM(defect_type))                                AS defect_type,
                UPPER(TRIM(severity))                                   AS severity,
                TRIM(location)                                          AS location,
                TRIM(detected_by)                                       AS detected_by,
                TRY_CAST(TRIM(event_timestamp) AS DATETIME2(6))         AS defect_time,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(defect_id)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_defect_records
        ) d
        LEFT JOIN (SELECT DISTINCT heat_id FROM silver.production_runs) pr
            ON d.heat_id = pr.heat_id
        WHERE d.rn = 1
    ) AS source
    ON target.defect_id = source.defect_id
    WHEN MATCHED THEN UPDATE SET
        target.heat_id         = source.heat_id,
        target.defect_type     = source.defect_type,
        target.severity        = source.severity,
        target.severity_rank   = source.severity_rank,
        target.location        = source.location,
        target.detected_by     = source.detected_by,
        target.defect_time     = source.defect_time,
        target._is_valid       = source._is_valid,
        target._transformed_at = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        defect_id,
        heat_id,
        defect_type,
        severity,
        severity_rank,
        location,
        detected_by,
        defect_time,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.defect_id,
        source.heat_id,
        source.defect_type,
        source.severity,
        source.severity_rank,
        source.location,
        source.detected_by,
        source.defect_time,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.defect_records;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.defect_records merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
