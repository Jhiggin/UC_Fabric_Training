# Microsoft Fabric Data Warehouse Training: Steel Manufacturing Demo

<!-- ![Microsoft Fabric](https://img.shields.io/badge/Microsoft%20Fabric-Data%20Warehouse-blue) -->

A hands-on training repository that teaches you how to build a complete data warehouse in **Microsoft Fabric** using a realistic steel manufacturing scenario. You will progress through raw data ingestion, cleansing and transformation, and star schema modeling -- all using T-SQL stored procedures orchestrated by Fabric Data Pipelines.

Contoso Steel, a fictional steel manufacturer, needs to consolidate production runs, equipment sensor readings, quality inspections, material inventory, defect records, and production orders into a single analytical platform. This repository walks you through that journey step by step.

---

## Architecture

The warehouse follows the **medallion architecture** pattern:

```
  CSV Files          Bronze Layer         Silver Layer          Gold Layer
 (Raw Data)         (Raw Ingestion)    (Cleansed / Typed)   (Star Schema)
 ┌──────────┐      ┌──────────────┐    ┌───────────────┐    ┌────────────────┐
 │production │      │raw_production│    │ production    │    │fact_production  │
 │  _runs    │─────>│   _runs      │───>│   _runs       │───>│fact_quality     │
 │quality_   │      │raw_quality_  │    │ quality_      │    │fact_defects     │
 │inspections│─────>│ inspections  │───>│  inspections   │    │                │
 │equipment_ │      │raw_equipment_│    │ equipment_    │    │dim_date        │
 │  sensors  │─────>│   sensors    │───>│  readings     │───>│dim_equipment   │
 │material_  │      │raw_material_ │    │ material_     │    │dim_steel_grade │
 │ inventory │─────>│  inventory   │───>│  inventory    │    │dim_customer    │
 │defect_    │      │raw_defect_   │    │ defect_       │    │dim_defect_type │
 │  records  │─────>│   records    │───>│  records      │    │                │
 │production_│      │raw_production│    │ production_   │    │                │
 │  _orders  │─────>│   _orders    │───>│  _orders      │    │                │
 └──────────┘      └──────────────┘    └───────────────┘    └────────────────┘
   Copy Data        All VARCHAR(500)    Typed, validated,     Dimensions +
   from Lakehouse   No transformations  derived columns       Fact tables
```

---

## Quick Start

1. **Set up your environment** -- Create a Fabric workspace, Lakehouse, and Data Warehouse ([Module 2](docs/02-prerequisites-and-setup.md))
2. **Generate data** -- Run the Python data generator or use the provided sample CSVs ([Module 3](docs/03-data-generation-and-upload.md))
3. **Create schemas and load Bronze** -- Run the setup and Bronze SQL scripts ([Modules 4-5](docs/04-warehouse-creation-and-schemas.md))
4. **Transform to Silver and Gold** -- Execute stored procedures for cleansing and star schema loading ([Modules 6-7](docs/06-silver-layer-transformations.md))
5. **Orchestrate with Pipelines** -- Wire everything together in a Fabric Data Pipeline ([Module 8](docs/08-pipeline-orchestration.md))

---

## Repository Structure

```
UC_Fabric_Training/
├── README.md
├── docs/
│   ├── 01-introduction.md
│   ├── 02-prerequisites-and-setup.md
│   ├── 03-data-generation-and-upload.md
│   ├── 04-warehouse-creation-and-schemas.md
│   ├── 05-bronze-layer-ingestion.md
│   ├── 06-silver-layer-transformations.md
│   ├── 07-gold-layer-analytics-model.md
│   ├── 08-pipeline-orchestration.md
│   ├── 09-validation-and-testing.md
│   └── 10-next-steps-and-extensions.md
├── src/
│   ├── data-generation/
│   │   ├── generate_steel_data.py
│   │   ├── config.py
│   │   └── requirements.txt
│   ├── sql/
│   │   ├── 00-setup/
│   │   │   └── 01_create_schemas.sql
│   │   ├── 01-bronze/
│   │   │   ├── 01_create_bronze_tables.sql
│   │   │   ├── 02_copy_into_bronze.sql
│   │   │   └── 03_bronze_validation.sql
│   │   ├── 02-silver/
│   │   │   ├── 01_create_silver_tables.sql
│   │   │   ├── 02_sp_transform_production_runs.sql
│   │   │   ├── 03_sp_transform_quality_inspections.sql
│   │   │   ├── 04_sp_transform_equipment_readings.sql
│   │   │   ├── 05_sp_transform_materials.sql
│   │   │   └── 06_sp_transform_defects.sql
│   │   ├── 03-gold/
│   │   │   ├── 01_create_gold_dimensions.sql
│   │   │   ├── 02_create_gold_facts.sql
│   │   │   ├── 03_sp_load_dim_date.sql
│   │   │   ├── 04_sp_load_dim_equipment.sql
│   │   │   ├── 05_sp_load_dim_steel_grade.sql
│   │   │   ├── 06_sp_load_dim_customer.sql
│   │   │   ├── 07_sp_load_dim_defect_type.sql
│   │   │   ├── 08_sp_load_fact_production.sql
│   │   │   ├── 09_sp_load_fact_quality.sql
│   │   │   └── 10_sp_load_fact_defects.sql
│   │   └── 04-analytics/
│   └── pipeline/
└── sample-data/
    ├── production_runs_sample.csv
    ├── quality_inspections_sample.csv
    ├── equipment_sensors_sample.csv
    ├── material_inventory_sample.csv
    ├── defect_records_sample.csv
    └── production_orders_sample.csv
```

---

## Modules

| # | Module | Description |
|---|--------|-------------|
| 1 | [Introduction](docs/01-introduction.md) | Business scenario, architecture overview, learning objectives |
| 2 | [Prerequisites and Setup](docs/02-prerequisites-and-setup.md) | Fabric workspace, Lakehouse, Warehouse, Python environment |
| 3 | [Data Generation and Upload](docs/03-data-generation-and-upload.md) | Generate synthetic data and upload to OneLake |
| 4 | [Warehouse Creation and Schemas](docs/04-warehouse-creation-and-schemas.md) | Create the Bronze, Silver, and Gold schemas |
| 5 | [Bronze Layer Ingestion](docs/05-bronze-layer-ingestion.md) | Copy Data activities for raw data loading |
| 6 | [Silver Layer Transformations](docs/06-silver-layer-transformations.md) | Cleansing, type casting, deduplication, validation |
| 7 | [Gold Layer Analytics Model](docs/07-gold-layer-analytics-model.md) | Star schema with dimensions and fact tables |
| 8 | [Pipeline Orchestration](docs/08-pipeline-orchestration.md) | Fabric Data Pipelines for end-to-end automation |
| 9 | [Validation and Testing](docs/09-validation-and-testing.md) | Layer-by-layer data quality checks |
| 10 | [Next Steps and Extensions](docs/10-next-steps-and-extensions.md) | Power BI, incremental loads, CI/CD, and more |

---

## Prerequisites

See [Module 2](docs/02-prerequisites-and-setup.md) for detailed setup instructions. In summary you will need:

- Microsoft Fabric capacity (trial or paid -- F2 or higher)
- A Fabric-enabled workspace
- Python 3.8+ (for the data generator)
- Basic T-SQL knowledge

---

## Data Model

The training uses six core entities representing a steel manufacturing operation:

| Entity | Description | Approximate Rows |
|--------|-------------|-----------------|
| Production Runs | Furnace heat records with temperatures, grades, and batch weights | 2,000 |
| Quality Inspections | Test results (tensile, hardness, etc.) linked to heats | 8,000 |
| Equipment Sensors | Real-time temperature, pressure, and vibration readings | 50,000 |
| Material Inventory | Raw materials, suppliers, and lot tracking | 500 |
| Defect Records | Quality defects detected during or after production | 1,200 |
| Production Orders | Customer orders driving production scheduling | 300 |

---

## Technology Stack

| Technology | Purpose |
|------------|---------|
| **Microsoft Fabric** | Unified analytics platform (workspace, Lakehouse, Warehouse) |
| **T-SQL** | Schema creation, stored procedures, validation queries |
| **Python** | Synthetic data generation with configurable quality issues |
| **Fabric Data Pipelines** | Orchestration, scheduling, and monitoring |

---

## Contributing

Contributions are welcome. To contribute:

1. Fork this repository
2. Create a feature branch (`git checkout -b feature/my-improvement`)
3. Commit your changes (`git commit -m "Add my improvement"`)
4. Push to the branch (`git push origin feature/my-improvement`)
5. Open a Pull Request

Please ensure any new SQL scripts follow the existing naming conventions and include header comments.

---

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details.
