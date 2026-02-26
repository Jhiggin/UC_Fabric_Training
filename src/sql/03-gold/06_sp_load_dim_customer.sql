-- ============================================================================
-- Script: 06_sp_load_dim_customer.sql
-- Description: Stored procedure to populate the customer dimension
-- Layer: Gold (Curated)
-- Notes: Derives customer segment from customer name using pattern matching.
--        Uses UPDATE + INSERT to upsert rows; the unknown member (key = -1)
--        is preserved because it is not in source.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_dim_customer
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Update existing dimension rows
    UPDATE tgt
    SET tgt.customer_segment = src.customer_segment
    FROM gold.dim_customer tgt
    INNER JOIN (
        SELECT DISTINCT
            po.customer AS customer_name,
            CASE
                WHEN po.customer LIKE '%Auto%'         THEN 'Automotive'
                WHEN po.customer LIKE '%Motor%'        THEN 'Automotive'
                WHEN po.customer LIKE '%Vehicle%'      THEN 'Automotive'
                WHEN po.customer LIKE '%Construct%'    THEN 'Construction'
                WHEN po.customer LIKE '%Build%'        THEN 'Construction'
                WHEN po.customer LIKE '%Appliance%'    THEN 'Appliances'
                WHEN po.customer LIKE '%Home%'         THEN 'Appliances'
                WHEN po.customer LIKE '%Aero%'         THEN 'Aerospace'
                WHEN po.customer LIKE '%Defense%'      THEN 'Defense'
                WHEN po.customer LIKE '%Energy%'       THEN 'Energy'
                WHEN po.customer LIKE '%Power%'        THEN 'Energy'
                WHEN po.customer LIKE '%Oil%'          THEN 'Energy'
                WHEN po.customer LIKE '%Pipe%'         THEN 'Industrial'
                WHEN po.customer LIKE '%Machine%'      THEN 'Industrial'
                WHEN po.customer LIKE '%Tool%'         THEN 'Industrial'
                WHEN po.customer LIKE '%Ship%'         THEN 'Marine'
                WHEN po.customer LIKE '%Marine%'       THEN 'Marine'
                WHEN po.customer LIKE '%Rail%'         THEN 'Transportation'
                WHEN po.customer LIKE '%Medical%'      THEN 'Medical'
                ELSE 'General Manufacturing'
            END AS customer_segment
        FROM silver.production_orders po
    ) src
        ON tgt.customer_name = src.customer_name;

    DECLARE @updated INT = @@ROWCOUNT;

    -- Insert new dimension rows with generated keys
    INSERT INTO gold.dim_customer (customer_key, customer_name, customer_segment)
    SELECT
        (SELECT ISNULL(MAX(customer_key), 0) FROM gold.dim_customer)
            + ROW_NUMBER() OVER (ORDER BY src.customer_name),
        src.customer_name,
        src.customer_segment
    FROM (
        SELECT DISTINCT
            po.customer AS customer_name,
            CASE
                WHEN po.customer LIKE '%Auto%'         THEN 'Automotive'
                WHEN po.customer LIKE '%Motor%'        THEN 'Automotive'
                WHEN po.customer LIKE '%Vehicle%'      THEN 'Automotive'
                WHEN po.customer LIKE '%Construct%'    THEN 'Construction'
                WHEN po.customer LIKE '%Build%'        THEN 'Construction'
                WHEN po.customer LIKE '%Appliance%'    THEN 'Appliances'
                WHEN po.customer LIKE '%Home%'         THEN 'Appliances'
                WHEN po.customer LIKE '%Aero%'         THEN 'Aerospace'
                WHEN po.customer LIKE '%Defense%'      THEN 'Defense'
                WHEN po.customer LIKE '%Energy%'       THEN 'Energy'
                WHEN po.customer LIKE '%Power%'        THEN 'Energy'
                WHEN po.customer LIKE '%Oil%'          THEN 'Energy'
                WHEN po.customer LIKE '%Pipe%'         THEN 'Industrial'
                WHEN po.customer LIKE '%Machine%'      THEN 'Industrial'
                WHEN po.customer LIKE '%Tool%'         THEN 'Industrial'
                WHEN po.customer LIKE '%Ship%'         THEN 'Marine'
                WHEN po.customer LIKE '%Marine%'       THEN 'Marine'
                WHEN po.customer LIKE '%Rail%'         THEN 'Transportation'
                WHEN po.customer LIKE '%Medical%'      THEN 'Medical'
                ELSE 'General Manufacturing'
            END AS customer_segment
        FROM silver.production_orders po
    ) src
    WHERE NOT EXISTS (
        SELECT 1 FROM gold.dim_customer tgt WHERE tgt.customer_name = src.customer_name
    );

    DECLARE @inserted INT = @@ROWCOUNT;

END;
GO
