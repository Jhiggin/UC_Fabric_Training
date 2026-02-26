-- ============================================================================
-- Script: 01_sample_queries.sql
-- Description: Business-oriented analytics queries against the Gold star schema
-- Layer: Analytics
-- Notes: These queries demonstrate common analytical patterns for steel
--        manufacturing operations. Run after the Gold layer is fully loaded.
-- ============================================================================

-- -------------------------------------------------------------------------
-- 1. Production Summary by Steel Grade
--    Total heats, average batch weight, average duration, total energy
-- -------------------------------------------------------------------------
SELECT
    dsg.steel_grade,
    dsg.grade_family,
    dsg.grade_category,
    COUNT(*)                            AS total_heats,
    AVG(fp.batch_weight_tons)           AS avg_batch_weight_tons,
    AVG(fp.duration_minutes)            AS avg_duration_minutes,
    SUM(fp.energy_kwh)                  AS total_energy_kwh,
    AVG(fp.energy_per_ton)              AS avg_energy_per_ton,
    AVG(fp.scrap_percentage)            AS avg_scrap_pct
FROM gold.fact_production fp
JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key
WHERE dsg.steel_grade_key > 0
GROUP BY dsg.steel_grade, dsg.grade_family, dsg.grade_category
ORDER BY total_heats DESC;
GO

-- -------------------------------------------------------------------------
-- 2. Quality Pass Rate by Month
--    Monthly pass/fail rates with trend analysis
-- -------------------------------------------------------------------------
SELECT
    dd.year,
    dd.month_number,
    dd.month_name,
    COUNT(*)                                        AS total_inspections,
    SUM(CAST(fq.is_pass AS INT))                    AS pass_count,
    COUNT(*) - SUM(CAST(fq.is_pass AS INT))         AS fail_count,
    CAST(SUM(CAST(fq.is_pass AS INT)) AS DECIMAL(7,2))
        / NULLIF(COUNT(*), 0) * 100                 AS pass_rate_pct,
    -- Month-over-month change placeholder (compare to previous month)
    LAG(
        CAST(SUM(CAST(fq.is_pass AS INT)) AS DECIMAL(7,2))
            / NULLIF(COUNT(*), 0) * 100,
        1
    ) OVER (ORDER BY dd.year, dd.month_number)      AS prev_month_pass_rate
FROM gold.fact_quality fq
JOIN gold.dim_date dd ON dd.date_key = fq.date_key
WHERE dd.date_key > 0
GROUP BY dd.year, dd.month_number, dd.month_name
ORDER BY dd.year, dd.month_number;
GO

-- -------------------------------------------------------------------------
-- 3. Defect Pareto Analysis
--    Defect count and cumulative percentage by type, ordered descending
-- -------------------------------------------------------------------------
SELECT
    ddt.defect_type,
    ddt.defect_category,
    COUNT(*)                                        AS defect_count,
    CAST(COUNT(*) AS DECIMAL(10,2))
        / NULLIF(SUM(COUNT(*)) OVER (), 0) * 100   AS pct_of_total,
    SUM(COUNT(*)) OVER (
        ORDER BY COUNT(*) DESC
        ROWS UNBOUNDED PRECEDING
    )                                               AS cumulative_count,
    CAST(
        SUM(COUNT(*)) OVER (
            ORDER BY COUNT(*) DESC
            ROWS UNBOUNDED PRECEDING
        ) AS DECIMAL(10,2)
    ) / NULLIF(SUM(COUNT(*)) OVER (), 0) * 100     AS cumulative_pct
FROM gold.fact_defects fd
JOIN gold.dim_defect_type ddt ON ddt.defect_type_key = fd.defect_type_key
WHERE ddt.defect_type_key > 0
GROUP BY ddt.defect_type, ddt.defect_category
ORDER BY defect_count DESC;
GO

-- -------------------------------------------------------------------------
-- 4. Equipment Utilization
--    Production runs per furnace, total weight, average energy per ton
-- -------------------------------------------------------------------------
SELECT
    de.equipment_id,
    de.equipment_type,
    de.equipment_category,
    COUNT(*)                            AS total_heats,
    SUM(fp.batch_weight_tons)           AS total_weight_tons,
    AVG(fp.duration_minutes)            AS avg_duration_minutes,
    AVG(fp.energy_per_ton)              AS avg_energy_per_ton,
    AVG(fp.scrap_percentage)            AS avg_scrap_pct,
    SUM(fp.energy_kwh)                  AS total_energy_kwh
FROM gold.fact_production fp
JOIN gold.dim_equipment de ON de.equipment_key = fp.equipment_key
WHERE de.equipment_key > 0
GROUP BY de.equipment_id, de.equipment_type, de.equipment_category
ORDER BY total_heats DESC;
GO

-- -------------------------------------------------------------------------
-- 5. Customer Order Fulfillment
--    Orders by customer with status breakdown and average lead time
-- -------------------------------------------------------------------------
SELECT
    dc.customer_name,
    dc.customer_segment,
    COUNT(*)                            AS total_orders,
    SUM(CASE WHEN po.status = 'Completed'  THEN 1 ELSE 0 END) AS completed,
    SUM(CASE WHEN po.status = 'In Progress' THEN 1 ELSE 0 END) AS in_progress,
    SUM(CASE WHEN po.status = 'Pending'    THEN 1 ELSE 0 END) AS pending,
    SUM(CASE WHEN po.status = 'Cancelled'  THEN 1 ELSE 0 END) AS cancelled,
    AVG(DATEDIFF(DAY, po.order_date, po.due_date))             AS avg_lead_time_days,
    SUM(po.quantity_tons)               AS total_quantity_tons
FROM silver.production_orders po
JOIN gold.dim_customer dc ON dc.customer_name = po.customer
GROUP BY dc.customer_name, dc.customer_segment
ORDER BY total_orders DESC;
GO

-- -------------------------------------------------------------------------
-- 6. Temperature Variance Analysis
--    Average temperature variance by steel grade and furnace,
--    flagging combinations with high variance
-- -------------------------------------------------------------------------
SELECT
    dsg.steel_grade,
    dsg.grade_family,
    de.equipment_id,
    de.equipment_type,
    COUNT(*)                            AS total_heats,
    AVG(fp.temp_variance_celsius)       AS avg_temp_variance,
    MIN(fp.temp_variance_celsius)       AS min_temp_variance,
    MAX(fp.temp_variance_celsius)       AS max_temp_variance,
    CASE
        WHEN ABS(AVG(fp.temp_variance_celsius)) > 20 THEN 'HIGH VARIANCE'
        WHEN ABS(AVG(fp.temp_variance_celsius)) > 10 THEN 'MODERATE VARIANCE'
        ELSE 'NORMAL'
    END AS variance_flag
FROM gold.fact_production fp
JOIN gold.dim_steel_grade dsg ON dsg.steel_grade_key = fp.steel_grade_key
JOIN gold.dim_equipment de    ON de.equipment_key = fp.equipment_key
WHERE dsg.steel_grade_key > 0
  AND de.equipment_key > 0
GROUP BY dsg.steel_grade, dsg.grade_family, de.equipment_id, de.equipment_type
ORDER BY ABS(AVG(fp.temp_variance_celsius)) DESC;
GO
