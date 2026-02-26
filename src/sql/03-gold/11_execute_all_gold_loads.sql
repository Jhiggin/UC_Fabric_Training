-- ============================================================================
-- Script: 11_execute_all_gold_loads.sql
-- Description: Execute all Gold layer load procedures in dependency order
-- Layer: Gold (Curated)
-- Notes: Dimensions must be loaded before facts since fact tables reference
--        dimension keys via lookups.
-- ============================================================================

PRINT '=== Loading Gold Layer ===';
PRINT '';

-- -------------------------------------------------------------------------
-- Stage 1: Load dimension tables (no inter-dependencies)
-- -------------------------------------------------------------------------
PRINT 'Loading dim_date...';
EXEC gold.sp_load_dim_date;
PRINT 'dim_date loaded.';

PRINT 'Loading dim_equipment...';
EXEC gold.sp_load_dim_equipment;
PRINT 'dim_equipment loaded.';

PRINT 'Loading dim_steel_grade...';
EXEC gold.sp_load_dim_steel_grade;
PRINT 'dim_steel_grade loaded.';

PRINT 'Loading dim_customer...';
EXEC gold.sp_load_dim_customer;
PRINT 'dim_customer loaded.';

PRINT 'Loading dim_defect_type...';
EXEC gold.sp_load_dim_defect_type;
PRINT 'dim_defect_type loaded.';

PRINT '';

-- -------------------------------------------------------------------------
-- Stage 2: Load fact tables (depend on dimensions)
-- -------------------------------------------------------------------------
PRINT 'Loading fact_production...';
EXEC gold.sp_load_fact_production;
PRINT 'fact_production loaded.';

PRINT 'Loading fact_quality...';
EXEC gold.sp_load_fact_quality;
PRINT 'fact_quality loaded.';

PRINT 'Loading fact_defects...';
EXEC gold.sp_load_fact_defects;
PRINT 'fact_defects loaded.';

PRINT '';
PRINT '=== Gold Layer Load Complete ===';
GO
