-- ============================================================================
-- Script: 07_sp_transform_orders.sql
-- Description: Transform raw production orders from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_production_orders must be populated
-- Notes: Deduplicates by order_id, keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_orders
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.production_orders;

    MERGE INTO silver.production_orders AS target
    USING (
        SELECT
            order_id,
            customer,
            product_type,
            quantity_tons,
            order_date,
            due_date,
            DATEDIFF(DAY, order_date, due_date)                     AS lead_time_days,
            priority,
            status,
            -- Validation: quantity must be positive, due_date must be after order_date
            CASE
                WHEN quantity_tons <= 0
                  OR due_date < order_date
                  OR order_date IS NULL
                  OR due_date IS NULL
                THEN 0
                ELSE 1
            END                                                     AS _is_valid
        FROM (
            SELECT
                TRIM(order_id)                                          AS order_id,
                TRIM(customer)                                          AS customer,
                UPPER(TRIM(product_type))                               AS product_type,
                TRY_CAST(TRIM(quantity_tons) AS DECIMAL(10,2))          AS quantity_tons,
                TRY_CAST(TRIM(order_date) AS DATE)                      AS order_date,
                TRY_CAST(TRIM(due_date)   AS DATE)                      AS due_date,
                UPPER(TRIM(priority))                                   AS priority,
                UPPER(TRIM(status))                                     AS status,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(order_id)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_production_orders
        ) deduped
        WHERE rn = 1
    ) AS source
    ON target.order_id = source.order_id
    WHEN MATCHED THEN UPDATE SET
        target.customer        = source.customer,
        target.product_type    = source.product_type,
        target.quantity_tons   = source.quantity_tons,
        target.order_date      = source.order_date,
        target.due_date        = source.due_date,
        target.lead_time_days  = source.lead_time_days,
        target.priority        = source.priority,
        target.status          = source.status,
        target._is_valid       = source._is_valid,
        target._transformed_at = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        order_id,
        customer,
        product_type,
        quantity_tons,
        order_date,
        due_date,
        lead_time_days,
        priority,
        status,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.order_id,
        source.customer,
        source.product_type,
        source.quantity_tons,
        source.order_date,
        source.due_date,
        source.lead_time_days,
        source.priority,
        source.status,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.production_orders;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.production_orders merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
