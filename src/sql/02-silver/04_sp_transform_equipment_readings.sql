-- ============================================================================
-- Script: 04_sp_transform_equipment_readings.sql
-- Description: Transform raw equipment sensor data from Bronze to Silver
-- Layer: Silver (Cleansed)
-- Dependencies: bronze.raw_equipment_sensors must be populated
-- Notes: Deduplicates by (sensor_id, reading_time), keeping the latest load
-- ============================================================================

CREATE OR ALTER PROCEDURE silver.sp_transform_equipment_readings
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();
    DECLARE @before INT;
    SELECT @before = COUNT(*) FROM silver.equipment_readings;

    MERGE INTO silver.equipment_readings AS target
    USING (
        SELECT
            sensor_id,
            equipment_id,
            reading_time,
            temperature,
            pressure,
            vibration,
            power_draw,
            coolant_flow,
            status,
            -- Range validation
            CASE
                WHEN temperature > 2000
                  OR pressure < 0
                  OR vibration > 100
                  OR reading_time IS NULL
                THEN 0
                ELSE 1
            END AS _is_valid
        FROM (
            SELECT
                TRIM(sensor_id)                                         AS sensor_id,
                TRIM(equipment_id)                                      AS equipment_id,
                TRY_CAST(TRIM(reading_time) AS DATETIME2(6))              AS reading_time,
                TRY_CAST(TRIM(temperature)  AS DECIMAL(8,2))           AS temperature,
                TRY_CAST(TRIM(pressure)     AS DECIMAL(8,2))           AS pressure,
                TRY_CAST(TRIM(vibration)    AS DECIMAL(8,2))           AS vibration,
                TRY_CAST(TRIM(power_draw)   AS DECIMAL(8,2))           AS power_draw,
                COALESCE(TRY_CAST(TRIM(coolant_flow) AS DECIMAL(8,2)), 0)
                                                                        AS coolant_flow,
                UPPER(TRIM(status))                                     AS status,
                ROW_NUMBER() OVER (
                    PARTITION BY TRIM(sensor_id), TRIM(reading_time)
                    ORDER BY _loaded_at DESC
                ) AS rn
            FROM bronze.raw_equipment_sensors
        ) deduped
        WHERE rn = 1
    ) AS source
    ON target.sensor_id = source.sensor_id AND target.reading_time = source.reading_time
    WHEN MATCHED THEN UPDATE SET
        target.equipment_id    = source.equipment_id,
        target.temperature     = source.temperature,
        target.pressure        = source.pressure,
        target.vibration       = source.vibration,
        target.power_draw      = source.power_draw,
        target.coolant_flow    = source.coolant_flow,
        target.status          = source.status,
        target._is_valid       = source._is_valid,
        target._transformed_at = GETDATE()
    WHEN NOT MATCHED THEN INSERT (
        sensor_id,
        equipment_id,
        reading_time,
        temperature,
        pressure,
        vibration,
        power_draw,
        coolant_flow,
        status,
        _is_valid,
        _transformed_at
    )
    VALUES (
        source.sensor_id,
        source.equipment_id,
        source.reading_time,
        source.temperature,
        source.pressure,
        source.vibration,
        source.power_draw,
        source.coolant_flow,
        source.status,
        source._is_valid,
        GETDATE()
    )
    ;

    DECLARE @total INT = @@ROWCOUNT;
    DECLARE @after INT;
    SELECT @after = COUNT(*) FROM silver.equipment_readings;
    DECLARE @inserted INT = @after - @before;
    DECLARE @updated INT = @total - @inserted;

    PRINT 'silver.equipment_readings merged: ' + CAST(@inserted AS VARCHAR(20)) + ' inserted, ' + CAST(@updated AS VARCHAR(20)) + ' updated';
END;
GO
