-- ============================================================================
-- Script: 10_sp_load_fact_defects.sql
-- Description: Stored procedure to load the defects fact table
-- Layer: Gold (Curated)
-- Notes: Joins silver.defect_records to silver.production_runs (for
--        steel_grade via heat_id), then to dimension tables. Derives
--        severity_rank for ordering. Only includes validated rows.
--        Uses UPDATE + INSERT on defect_id for incremental loading.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_fact_defects
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing fact rows
    UPDATE tgt
    SET tgt.date_key         = src.date_key,
        tgt.steel_grade_key  = src.steel_grade_key,
        tgt.defect_type_key  = src.defect_type_key,
        tgt.heat_id          = src.heat_id,
        tgt.severity         = src.severity,
        tgt.severity_rank    = src.severity_rank,
        tgt.location         = src.location
    FROM gold.fact_defects tgt
    INNER JOIN (
        SELECT
            COALESCE(dd.date_key, -1)           AS date_key,
            COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
            COALESCE(ddt.defect_type_key, -1)   AS defect_type_key,
            dr.defect_id,
            dr.heat_id,
            dr.severity,
            CASE dr.severity
                WHEN 'Critical' THEN 1
                WHEN 'High'     THEN 2
                WHEN 'Medium'   THEN 3
                WHEN 'Low'      THEN 4
                ELSE 5
            END AS severity_rank,
            dr.location
        FROM silver.defect_records dr
        LEFT JOIN silver.production_runs pr
            ON pr.heat_id = dr.heat_id
        LEFT JOIN gold.dim_date dd
            ON dd.date_key = CONVERT(INT, FORMAT(CAST(dr.defect_time AS DATE), 'yyyyMMdd'))
        LEFT JOIN gold.dim_steel_grade dsg
            ON dsg.steel_grade = pr.steel_grade
        LEFT JOIN gold.dim_defect_type ddt
            ON ddt.defect_type = dr.defect_type
        WHERE dr._is_valid = 1
    ) src ON tgt.defect_id = src.defect_id;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new fact rows with generated keys
    INSERT INTO gold.fact_defects (defect_key, date_key, steel_grade_key, defect_type_key, defect_id,
            heat_id, severity, severity_rank, location)
    SELECT
        (SELECT ISNULL(MAX(defect_key), 0) FROM gold.fact_defects)
            + ROW_NUMBER() OVER (ORDER BY dr.defect_id),
        COALESCE(dd.date_key, -1)           AS date_key,
        COALESCE(dsg.steel_grade_key, -1)   AS steel_grade_key,
        COALESCE(ddt.defect_type_key, -1)   AS defect_type_key,
        dr.defect_id,
        dr.heat_id,
        dr.severity,
        CASE dr.severity
            WHEN 'Critical' THEN 1
            WHEN 'High'     THEN 2
            WHEN 'Medium'   THEN 3
            WHEN 'Low'      THEN 4
            ELSE 5
        END AS severity_rank,
        dr.location
    FROM silver.defect_records dr
    LEFT JOIN silver.production_runs pr
        ON pr.heat_id = dr.heat_id
    LEFT JOIN gold.dim_date dd
        ON dd.date_key = CONVERT(INT, FORMAT(CAST(dr.defect_time AS DATE), 'yyyyMMdd'))
    LEFT JOIN gold.dim_steel_grade dsg
        ON dsg.steel_grade = pr.steel_grade
    LEFT JOIN gold.dim_defect_type ddt
        ON ddt.defect_type = dr.defect_type
    WHERE dr._is_valid = 1
      AND NOT EXISTS (
          SELECT 1 FROM gold.fact_defects f WHERE f.defect_id = dr.defect_id
      );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
