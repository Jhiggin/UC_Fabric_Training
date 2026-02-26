# Module 3: Data Generation and Upload

## What You'll Learn

- How the synthetic data generator works
- What data quality issues are intentionally injected
- How to generate a full data set or use the provided samples
- How to upload CSV files to your Fabric Lakehouse

---

## Overview

Rather than using a static data set, this training includes a Python data generator ([`src/data-generation/generate_steel_data.py`](../src/data-generation/generate_steel_data.py)) that produces realistic steel manufacturing data **with intentional quality issues**. These issues are what you will detect and fix in the Silver layer transformations.

The generator is seeded (`SEED = 42`) for reproducibility -- running it twice produces the same output.

---

## Option A: Generate a Full Data Set

If you completed the Python setup in [Module 2](02-prerequisites-and-setup.md), run:

```bash
cd src/data-generation
python generate_steel_data.py
```

By default, CSV files are written to a `data/` directory two levels up from the script. You can specify a custom output directory:

```bash
python generate_steel_data.py --output-dir /path/to/output
```

### Expected Output

```
Output directory: /your/path/data

  Generating production_runs (2000 rows)...
  Generating quality_inspections (8000 rows)...
  Generating equipment_sensors (50000 rows)...
  Generating material_inventory (500 rows)...
  Generating defect_records (1200 rows)...
  Generating production_orders (300 rows)...

Writing CSV files...
  production_runs.csv -> 2000 rows
  quality_inspections.csv -> 8000 rows
  equipment_sensors.csv -> 50000 rows
  material_inventory.csv -> 500 rows
  defect_records.csv -> 1200 rows
  production_orders.csv -> 300 rows

Data generation complete!
Total rows generated: 62,000
```

### Generated Files

| File | Rows | Description |
|------|------|-------------|
| `production_runs.csv` | 2,000 | Furnace heats with temperatures, grades, batch weights |
| `quality_inspections.csv` | 8,000 | Test results linked to heats |
| `equipment_sensors.csv` | 50,000 | Sensor readings from furnaces and equipment |
| `material_inventory.csv` | 500 | Raw material stock and suppliers |
| `defect_records.csv` | 1,200 | Quality defects linked to heats |
| `production_orders.csv` | 300 | Customer orders with priorities and due dates |

---

## Option B: Use Sample Data

If you skipped the Python setup, the repository includes small sample files in [`sample-data/`](../sample-data/) with approximately 10-12 rows each. These files contain representative data including quality issues, so they work for learning purposes.

To use the samples, upload the files from `sample-data/` instead of from `data/` in the upload steps below.

> **Note:** Row counts in validation queries will differ when using sample data. The full data set is recommended for a more realistic experience.

---

## Data Quality Issues

The generator intentionally injects several categories of data quality problems. These are configured in [`src/data-generation/config.py`](../src/data-generation/config.py):

| Issue | Rate | Example | Fixed In |
|-------|------|---------|----------|
| **Mixed date formats** | 5% | `01/15/2024` instead of `2024-01-15` | Silver (`TRY_CAST`) |
| **Inconsistent casing** | 10% | `304l` instead of `304L`, `pass` instead of `PASS` | Silver (`UPPER(TRIM())`) |
| **Trailing whitespace** | 5% | `Day  ` instead of `Day` | Silver (`TRIM()`) |
| **NULL values** | 3% | Missing `energy_kwh`, `scrap_percentage` | Silver (`COALESCE`) |
| **Duplicate rows** | 2% | Repeated sensor readings with same sensor_id and timestamp | Silver (`ROW_NUMBER()`) |
| **Out-of-range values** | 2% | Temperature > 2000, negative pressure | Silver (`_is_valid` flag) |
| **Orphan foreign keys** | 1% | `heat_id` in inspections that does not exist in production runs | Silver (FK validation) |

These issues are realistic -- they mirror what you encounter when ingesting data from operational systems, IoT devices, and manual entry processes.

---

## Uploading CSVs to Lakehouse

### Step 1: Open Your Lakehouse

1. Navigate to your Fabric workspace
2. Click on `steel_lakehouse` to open it
3. In the left panel, expand **Files**

### Step 2: Create a Folder

1. Click **New subfolder** (or the **...** menu on Files)
2. Name the folder `steel-manufacturing`
3. Click **Create**

### Step 3: Upload CSV Files

1. Open the `steel-manufacturing` folder
2. Click **Upload** > **Upload files**
3. Select all six CSV files from either `data/` (full set) or `sample-data/` (samples)
4. Click **Upload**
5. Wait for all uploads to complete

### Step 4: Verify the Upload

After uploading, your Lakehouse Files section should show:

```
Files/
└── steel-manufacturing/
    ├── production_runs.csv
    ├── quality_inspections.csv
    ├── equipment_sensors.csv
    ├── material_inventory.csv
    ├── defect_records.csv
    └── production_orders.csv
```

> **Tip:** These files will be accessed by the Data Pipeline's Copy Data activities in [Module 5](05-bronze-layer-ingestion.md). The Copy Data activity handles Lakehouse authentication automatically -- no manual URL construction required.

---

## Summary

You now have six CSV files uploaded to your Fabric Lakehouse in the `Files/steel-manufacturing/` folder. These files contain realistic manufacturing data with intentional quality issues that you will handle during Silver layer transformations. In the next modules, Copy Data pipeline activities will load these files into the Data Warehouse.

---

**Next Module:** [Module 4: Warehouse Creation and Schemas](04-warehouse-creation-and-schemas.md)
