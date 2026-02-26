-- ============================================================================
-- Script: 05_sp_transform_materials.sql
-- Description: Transform raw material inventory from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_material_inventory must be populated
-- Notes: Deduplicates by material_id, keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_materials
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.material_inventory;

    MERGE INTO silver.material_inventory AS target
    USING (
        SELECT
            material_id,
            material_type,
            quantity_kg,
            supplier,
            received_date,
            lot_number,
            grade,
            cost_per_kg,
            -- Validation: quantity must be positive, dates must parse
            CASE
                WHEN quantity_kg <= 0
                  OR received_date IS NULL
                THEN 0
                ELSE 1
            END                                                     AS _is_valid
        FROM (
            SELECT
                TRIM(material_id)                                       AS material_id,
                UPPER(TRIM(material_type))                              AS material_type,
                TRY_CAST(TRIM(quantity_kg) AS DECIMAL(12,2))            AS quantity_kg,
                TRIM(supplier)                                          AS supplier,
                TRY_CAST(TRIM(received_date) AS DATE)                   AS received_date,
                TRIM(lot_number)                                        AS lot_number,
                UPPER(TRIM(grade))                                      AS grade,
                TRY_CAST(TRIM(cost_per_kg) AS DECIMAL(8,2))            AS cost_per_kg,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(material_id)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_material_inventory
        ) deduped
        WHERE rn = 1
    ) AS source
    ON target.material_id = source.material_id
    WHEN MATCHED THEN UPDATE SET
        target.material_type   = source.material_type,
        target.quantity_kg     = source.quantity_kg,
        target.supplier        = source.supplier,
        target.received_date   = source.received_date,
        target.lot_number      = source.lot_number,
        target.grade           = source.grade,
        target.cost_per_kg     = source.cost_per_kg,
        target._is_valid       = source._is_valid,
        target._transformed_at = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        material_id,
        material_type,
        quantity_kg,
        supplier,
        received_date,
        lot_number,
        grade,
        cost_per_kg,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.material_id,
        source.material_type,
        source.quantity_kg,
        source.supplier,
        source.received_date,
        source.lot_number,
        source.grade,
        source.cost_per_kg,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.material_inventory;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.material_inventory merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
