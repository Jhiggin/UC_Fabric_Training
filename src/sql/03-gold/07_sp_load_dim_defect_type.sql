-- ============================================================================
-- Script: 07_sp_load_dim_defect_type.sql
-- Description: Stored procedure to populate the defect type dimension
-- Layer: Gold (Curated)
-- Notes: Derives defect category (Surface, Internal, Structural) from
--        the defect type name. Uses UPDATE + INSERT to upsert rows; the
--        unknown member (key = -1) is preserved because it is not in source.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_dim_defect_type
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing dimension rows
    UPDATE tgt
    SET tgt.defect_category = src.defect_category
    FROM gold.dim_defect_type tgt
    INNER JOIN (
        SELECT DISTINCT
            dr.defect_type,
            CASE
                WHEN dr.defect_type IN ('Surface Crack', 'Scale', 'Decarburization')
                    THEN 'Surface'
                WHEN dr.defect_type IN ('Inclusion', 'Porosity', 'Segregation')
                    THEN 'Internal'
                WHEN dr.defect_type IN ('Lamination', 'Edge Crack')
                    THEN 'Structural'
                ELSE 'Other'
            END AS defect_category
        FROM silver.defect_records dr
    ) src
        ON tgt.defect_type = src.defect_type;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new dimension rows with generated keys
    INSERT INTO gold.dim_defect_type (defect_type_key, defect_type, defect_category)
    SELECT
        (SELECT ISNULL(MAX(defect_type_key), 0) FROM gold.dim_defect_type)
            + ROW_NUMBER() OVER (ORDER BY src.defect_type),
        src.defect_type,
        src.defect_category
    FROM (
        SELECT DISTINCT
            dr.defect_type,
            CASE
                WHEN dr.defect_type IN ('Surface Crack', 'Scale', 'Decarburization')
                    THEN 'Surface'
                WHEN dr.defect_type IN ('Inclusion', 'Porosity', 'Segregation')
                    THEN 'Internal'
                WHEN dr.defect_type IN ('Lamination', 'Edge Crack')
                    THEN 'Structural'
                ELSE 'Other'
            END AS defect_category
        FROM silver.defect_records dr
    ) src
    WHERE NOT EXISTS (
        SELECT 1 FROM gold.dim_defect_type tgt WHERE tgt.defect_type = src.defect_type
    );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
