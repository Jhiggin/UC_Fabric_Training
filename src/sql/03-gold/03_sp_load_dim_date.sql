-- ============================================================================
-- Script: 03_sp_load_dim_date.sql
-- Description: Stored procedure to populate the date dimension
-- Layer: Gold (Curated)
-- Notes: Generates one row per day for the full year 2024. Skips if already
--        populated. The unknown member (key = -1) is preserved by truncating
--        and re-inserting it.
-- ============================================================================

CREATE OR ALTER PROCEDURE gold.sp_load_dim_date
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @start_time DATETIME2(6) = GETDATE();

    -- Skip if already populated
    IF EXISTS (SELECT 1 FROM gold.dim_date WHERE date_key > 0)
    BEGIN
        PRINT 'gold.dim_date: SKIPPED - already populated.';
        RETURN;
    END;

    -- Clear existing data
    TRUNCATE TABLE gold.dim_date;

    -- Re-insert the unknown member
    INSERT INTO gold.dim_date (date_key, full_date, day_of_week, day_name, day_of_month,
        day_of_year, week_of_year, month_number, month_name, quarter, year, is_weekend)
    VALUES (-1, '1900-01-01', 0, 'Unknown', 0, 0, 0, 0, 'Unknown', 0, 0, 0);

    -- Generate date rows for 2024
    DECLARE @current_date DATE = '2024-01-01';
    DECLARE @end_date DATE = '2024-12-31';
    DECLARE @row_count INT = 0;

    WHILE @current_date <= @end_date
    BEGIN
        INSERT INTO gold.dim_date (
            date_key,
            full_date,
            day_of_week,
            day_name,
            day_of_month,
            day_of_year,
            week_of_year,
            month_number,
            month_name,
            quarter,
            year,
            is_weekend
        )
        VALUES (
            CONVERT(INT, FORMAT(@current_date, 'yyyyMMdd')),
            @current_date,
            DATEPART(WEEKDAY, @current_date),
            DATENAME(WEEKDAY, @current_date),
            DATEPART(DAY, @current_date),
            DATEPART(DAYOFYEAR, @current_date),
            DATEPART(WEEK, @current_date),
            DATEPART(MONTH, @current_date),
            DATENAME(MONTH, @current_date),
            DATEPART(QUARTER, @current_date),
            DATEPART(YEAR, @current_date),
            CASE WHEN DATEPART(WEEKDAY, @current_date) IN (1, 7) THEN 1 ELSE 0 END
        );

        SET @current_date = DATEADD(DAY, 1, @current_date);
        SET @row_count = @row_count + 1;
    END;

END;
GO
