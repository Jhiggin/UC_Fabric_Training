-- ============================================================================
-- Script: 04_sp_load_dim_equipment.sql
-- Description: Stored procedure to populate the equipment dimension
-- Layer: Gold (Curated)
-- Notes: Sources equipment IDs from both silver.equipment_readings and
--        silver.production_runs (furnace_id). Derives type and category
--        from the equipment ID prefix. Uses UPDATE + INSERT to upsert rows;
--        the unknown member (key = -1) is preserved because it is not in source.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_dim_equipment
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing dimension rows
    UPDATE tgt
    SET tgt.equipment_type     = src.equipment_type,
        tgt.equipment_category = src.equipment_category
    FROM gold.dim_equipment tgt
    INNER JOIN (
        SELECT DISTINCT
            eq.equipment_id,
            CASE
                WHEN eq.equipment_id LIKE 'EAF%' THEN 'Electric Arc Furnace'
                WHEN eq.equipment_id LIKE 'BOF%' THEN 'Basic Oxygen Furnace'
                WHEN eq.equipment_id LIKE 'AOD%' THEN 'Argon Oxygen Decarburization'
                WHEN eq.equipment_id LIKE 'IF%'  THEN 'Induction Furnace'
                WHEN eq.equipment_id LIKE 'SEN%' THEN 'Sensor'
                WHEN eq.equipment_id LIKE 'CCM%' THEN 'Continuous Caster'
                WHEN eq.equipment_id LIKE 'LF%'  THEN 'Ladle Furnace'
                ELSE 'Other'
            END AS equipment_type,
            CASE
                WHEN eq.equipment_id LIKE 'EAF%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'BOF%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'AOD%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'IF%'  THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'SEN%' THEN 'Sensor'
                WHEN eq.equipment_id LIKE 'CCM%' THEN 'Casting'
                WHEN eq.equipment_id LIKE 'LF%'  THEN 'Furnace'
                ELSE 'Other'
            END AS equipment_category
        FROM (
            SELECT equipment_id FROM silver.equipment_readings
            UNION
            SELECT furnace_id AS equipment_id FROM silver.production_runs
        ) eq
    ) src
        ON tgt.equipment_id = src.equipment_id;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new dimension rows with generated keys
    INSERT INTO gold.dim_equipment (equipment_key, equipment_id, equipment_type, equipment_category)
    SELECT
        (SELECT ISNULL(MAX(equipment_key), 0) FROM gold.dim_equipment)
            + ROW_NUMBER() OVER (ORDER BY src.equipment_id),
        src.equipment_id,
        src.equipment_type,
        src.equipment_category
    FROM (
        SELECT DISTINCT
            eq.equipment_id,
            CASE
                WHEN eq.equipment_id LIKE 'EAF%' THEN 'Electric Arc Furnace'
                WHEN eq.equipment_id LIKE 'BOF%' THEN 'Basic Oxygen Furnace'
                WHEN eq.equipment_id LIKE 'AOD%' THEN 'Argon Oxygen Decarburization'
                WHEN eq.equipment_id LIKE 'IF%'  THEN 'Induction Furnace'
                WHEN eq.equipment_id LIKE 'SEN%' THEN 'Sensor'
                WHEN eq.equipment_id LIKE 'CCM%' THEN 'Continuous Caster'
                WHEN eq.equipment_id LIKE 'LF%'  THEN 'Ladle Furnace'
                ELSE 'Other'
            END AS equipment_type,
            CASE
                WHEN eq.equipment_id LIKE 'EAF%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'BOF%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'AOD%' THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'IF%'  THEN 'Furnace'
                WHEN eq.equipment_id LIKE 'SEN%' THEN 'Sensor'
                WHEN eq.equipment_id LIKE 'CCM%' THEN 'Casting'
                WHEN eq.equipment_id LIKE 'LF%'  THEN 'Furnace'
                ELSE 'Other'
            END AS equipment_category
        FROM (
            SELECT equipment_id FROM silver.equipment_readings
            UNION
            SELECT furnace_id AS equipment_id FROM silver.production_runs
        ) eq
    ) src
    WHERE NOT EXISTS (
        SELECT 1 FROM gold.dim_equipment tgt WHERE tgt.equipment_id = src.equipment_id
    );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
