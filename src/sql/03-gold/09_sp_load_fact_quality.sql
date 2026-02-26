-- ============================================================================
-- Script: 09_sp_load_fact_quality.sql
-- Description: Stored procedure to load the quality fact table
-- Layer: Gold (Curated)
-- Notes: Joins silver.quality_inspections to silver.production_runs (to
--        resolve steel_grade via heat_id), then to dimension tables.
--        Only includes validated rows (_is_valid = 1). Uses UPDATE + INSERT
--        on inspection_id for incremental loading.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_fact_quality
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing fact rows
    UPDATE tgt
    SET tgt.date_key              = src.date_key,
        tgt.steel_grade_key       = src.steel_grade_key,
        tgt.heat_id               = src.heat_id,
        tgt.test_type             = src.test_type,
        tgt.measurement           = src.measurement,
        tgt.target_value          = src.target_value,
        tgt.measurement_variance  = src.measurement_variance,
        tgt.result                = src.result,
        tgt.is_pass               = src.is_pass
    FROM gold.fact_quality tgt
    INNER JOIN (
        SELECT
            COALESCE(dd.date_key, -1)           AS date_key,
            COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
            qi.heat_id,
            qi.inspection_id,
            qi.test_type,
            qi.measurement,
            qi.target_value,
            qi.measurement - qi.target_value     AS measurement_variance,
            qi.result,
            CASE WHEN qi.result = 'PASS' THEN 1 ELSE 0 END AS is_pass
        FROM silver.quality_inspections qi
        LEFT JOIN silver.production_runs pr
            ON pr.heat_id = qi.heat_id
        LEFT JOIN gold.dim_date dd
            ON dd.date_key = CONVERT(INT, FORMAT(CAST(qi.inspection_time AS DATE), 'yyyyMMdd'))
        LEFT JOIN gold.dim_steel_grade dsg
            ON dsg.steel_grade = pr.steel_grade
        WHERE qi._is_valid = 1
    ) src ON tgt.inspection_id = src.inspection_id;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new fact rows with generated keys
    INSERT INTO gold.fact_quality (quality_key, date_key, steel_grade_key, heat_id, inspection_id,
            test_type, measurement, target_value, measurement_variance, result, is_pass)
    SELECT
        (SELECT ISNULL(MAX(quality_key), 0) FROM gold.fact_quality)
            + ROW_NUMBER() OVER (ORDER BY qi.inspection_id),
        COALESCE(dd.date_key, -1)           AS date_key,
        COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
        qi.heat_id,
        qi.inspection_id,
        qi.test_type,
        qi.measurement,
        qi.target_value,
        qi.measurement - qi.target_value     AS measurement_variance,
        qi.result,
        CASE WHEN qi.result = 'PASS' THEN 1 ELSE 0 END AS is_pass
    FROM silver.quality_inspections qi
    LEFT JOIN silver.production_runs pr
        ON pr.heat_id = qi.heat_id
    LEFT JOIN gold.dim_date dd
        ON dd.date_key = CONVERT(INT, FORMAT(CAST(qi.inspection_time AS DATE), 'yyyyMMdd'))
    LEFT JOIN gold.dim_steel_grade dsg
        ON dsg.steel_grade = pr.steel_grade
    WHERE qi._is_valid = 1
      AND NOT EXISTS (
          SELECT 1 FROM gold.fact_quality f WHERE f.inspection_id = qi.inspection_id
      );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
