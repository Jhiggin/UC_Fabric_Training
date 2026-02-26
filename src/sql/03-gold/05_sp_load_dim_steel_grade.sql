-- ============================================================================
-- Script: 05_sp_load_dim_steel_grade.sql
-- Description: Stored procedure to populate the steel grade dimension
-- Layer: Gold (Curated)
-- Notes: Derives grade family and category from the steel grade code.
--        Uses UPDATE + INSERT to upsert rows; the unknown member (key = -1)
--        is preserved because it is not in source.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_dim_steel_grade
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing dimension rows
    UPDATE tgt
    SET tgt.grade_family   = src.grade_family,
        tgt.grade_category = src.grade_category
    FROM gold.dim_steel_grade tgt
    INNER JOIN (
        SELECT DISTINCT
            pr.steel_grade,
            CASE pr.steel_grade
                WHEN '304L'   THEN 'Austenitic Stainless'
                WHEN '316L'   THEN 'Austenitic Stainless'
                WHEN '410'    THEN 'Martensitic Stainless'
                WHEN '420'    THEN 'Martensitic Stainless'
                WHEN '430'    THEN 'Ferritic Stainless'
                WHEN '2205'   THEN 'Duplex Stainless'
                WHEN '17-4PH' THEN 'Precipitation Hardened'
                WHEN 'A36'    THEN 'Carbon Steel'
                WHEN '1018'   THEN 'Carbon Steel'
                WHEN '4140'   THEN 'Alloy Steel'
                ELSE 'Other'
            END AS grade_family,
            CASE
                WHEN pr.steel_grade IN ('304L', '316L', '410', '420', '430', '2205', '17-4PH')
                    THEN 'Stainless'
                WHEN pr.steel_grade IN ('A36', '1018')
                    THEN 'Carbon'
                WHEN pr.steel_grade IN ('4140')
                    THEN 'Alloy'
                ELSE 'Other'
            END AS grade_category
        FROM silver.production_runs pr
    ) src
        ON tgt.steel_grade = src.steel_grade;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new dimension rows with generated keys
    INSERT INTO gold.dim_steel_grade (steel_grade_key, steel_grade, grade_family, grade_category)
    SELECT
        (SELECT ISNULL(MAX(steel_grade_key), 0) FROM gold.dim_steel_grade)
            + ROW_NUMBER() OVER (ORDER BY src.steel_grade),
        src.steel_grade,
        src.grade_family,
        src.grade_category
    FROM (
        SELECT DISTINCT
            pr.steel_grade,
            CASE pr.steel_grade
                WHEN '304L'   THEN 'Austenitic Stainless'
                WHEN '316L'   THEN 'Austenitic Stainless'
                WHEN '410'    THEN 'Martensitic Stainless'
                WHEN '420'    THEN 'Martensitic Stainless'
                WHEN '430'    THEN 'Ferritic Stainless'
                WHEN '2205'   THEN 'Duplex Stainless'
                WHEN '17-4PH' THEN 'Precipitation Hardened'
                WHEN 'A36'    THEN 'Carbon Steel'
                WHEN '1018'   THEN 'Carbon Steel'
                WHEN '4140'   THEN 'Alloy Steel'
                ELSE 'Other'
            END AS grade_family,
            CASE
                WHEN pr.steel_grade IN ('304L', '316L', '410', '420', '430', '2205', '17-4PH')
                    THEN 'Stainless'
                WHEN pr.steel_grade IN ('A36', '1018')
                    THEN 'Carbon'
                WHEN pr.steel_grade IN ('4140')
                    THEN 'Alloy'
                ELSE 'Other'
            END AS grade_category
        FROM silver.production_runs pr
    ) src
    WHERE NOT EXISTS (
        SELECT 1 FROM gold.dim_steel_grade tgt WHERE tgt.steel_grade = src.steel_grade
    );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
