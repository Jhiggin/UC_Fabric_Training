-- ============================================================================
-- Script: 08_execute_all_silver_transforms.sql
-- Description: Execute all Silver layer transformation procedures in order
-- Layer: Silver (Cleansed)
-- Notes: Production runs MUST run first because quality_inspections and
--        defect_records reference it for foreign key validation.
-- ============================================================================

-- Step 1: Transform production runs (other transforms depend on this)
PRINT '--- Transforming production runs ---';
EXEC silver.sp_transform_production_runs;
GO

-- Step 2: Transform quality inspections (references silver.production_runs)
PRINT '--- Transforming quality inspections ---';
EXEC silver.sp_transform_quality_inspections;
GO

-- Step 3: Transform equipment readings (independent, includes dedup)
PRINT '--- Transforming equipment readings ---';
EXEC silver.sp_transform_equipment_readings;
GO

-- Step 4: Transform material inventory (independent)
PRINT '--- Transforming materials ---';
EXEC silver.sp_transform_materials;
GO

-- Step 5: Transform defect records (references silver.production_runs)
PRINT '--- Transforming defects ---';
EXEC silver.sp_transform_defects;
GO

-- Step 6: Transform production orders (independent)
PRINT '--- Transforming orders ---';
EXEC silver.sp_transform_orders;
GO

PRINT '=== All Silver transforms complete ===';
GO
