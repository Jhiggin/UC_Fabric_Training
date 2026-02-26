# Module 1: Introduction

## What You'll Learn

- The business scenario driving this project
- What the medallion architecture is and why it matters
- What Microsoft Fabric and Fabric Data Warehouse are
- An overview of every module in this training

---

## What You'll Build

By the end of this training you will have built an **end-to-end data warehouse** in Microsoft Fabric that:

- Ingests six raw CSV data sets into a Bronze layer using **Copy Data** pipeline activities
- Cleanses, validates, and standardizes that data in a Silver layer using T-SQL stored procedures
- Produces a star schema in a Gold layer with five dimension tables and three fact tables
- Orchestrates the entire flow through a Fabric Data Pipeline that can be scheduled and monitored

Everything is implemented with T-SQL and Fabric-native tooling -- no Spark notebooks or external orchestrators required.

---

## Business Scenario

**Contoso Steel** is a mid-sized steel manufacturer operating multiple furnace types (Electric Arc Furnaces, Basic Oxygen Furnaces, Induction Furnaces, and an Argon Oxygen Decarburization unit). The company needs to consolidate six operational data streams into a single analytical platform:

| Data Stream | Description |
|-------------|-------------|
| **Production Runs** | Furnace heats recording steel grades, temperatures, batch weights, and energy consumption |
| **Quality Inspections** | Test results (tensile strength, hardness, impact, ultrasonic, etc.) linked to specific heats |
| **Equipment Sensors** | High-frequency readings of temperature, pressure, vibration, power draw, and coolant flow |
| **Material Inventory** | Raw material stock levels, suppliers, lot numbers, and cost tracking |
| **Defect Records** | Quality defects (surface cracks, inclusions, porosity, etc.) detected during or after production |
| **Production Orders** | Customer orders with product types, quantities, priorities, and due dates |

Today these data sets live in separate operational systems with inconsistent formats, duplicate records, missing values, and mixed date formats. The goal is to build a warehouse that data analysts and Power BI report builders can trust.

---

## Architecture Overview

This project follows the **medallion architecture** (also called multi-hop architecture), a layered approach to data quality:

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        Fabric Data Pipeline                             │
│    ┌──────────┐       ┌──────────┐       ┌──────────┐                  │
│    │  STAGE 1 │──────>│  STAGE 2 │──────>│  STAGE 3 │                  │
│    │  Bronze  │       │  Silver  │       │   Gold   │                  │
│    └──────────┘       └──────────┘       └──────────┘                  │
└─────────────────────────────────────────────────────────────────────────┘

  Bronze (Raw)            Silver (Cleansed)         Gold (Curated)
  ─────────────           ─────────────────         ──────────────
  - All VARCHAR(500)      - Proper data types       - Star schema
  - No transformations    - TRIM + UPPER            - Dimension tables
  - Copy Data from CSV    - TRY_CAST for dates      - Fact tables
  - Metadata columns      - Deduplication           - Surrogate keys
    (_loaded_at,          - FK validation           - Business metrics
     _source_file)        - _is_valid flag            (energy_per_ton,
                          - Derived columns            measurement_variance)
                            (duration_minutes,
                             temp_variance)
```

### Why Medallion?

| Benefit | Explanation |
|---------|-------------|
| **Debuggability** | Raw data is always preserved in Bronze for auditing and replay |
| **Incremental improvement** | Each layer adds a specific kind of value (typing, cleaning, modeling) |
| **Clear contracts** | Consumers of each layer know what quality level to expect |
| **Reprocessing** | If transformation logic changes, Silver and Gold can be rebuilt from Bronze |

---

## Learning Objectives

By completing all ten modules you will be able to:

1. **Explain the medallion architecture** and when to use Bronze, Silver, and Gold layers
2. **Use Copy Data pipeline activities** to bulk-load CSV data from Lakehouse into a Fabric Data Warehouse
3. **Write T-SQL stored procedures** that cleanse, validate, and transform raw data
4. **Apply common data quality patterns** -- `TRY_CAST`, `UPPER(TRIM())`, `ROW_NUMBER()` deduplication, FK validation, range checks
5. **Design a star schema** with dimension and fact tables suitable for Power BI
6. **Build a Fabric Data Pipeline** that orchestrates Bronze, Silver, and Gold stages with dependency management
7. **Validate data at every layer** using targeted SQL queries
8. **Troubleshoot common issues** in Fabric warehousing (path errors, date parsing, identity columns, pipeline failures)

---

## What is Microsoft Fabric?

Microsoft Fabric is a unified analytics platform that brings together data engineering, data warehousing, data science, real-time analytics, and business intelligence into a single SaaS product. Key characteristics:

- **OneLake**: A single data lake for the entire organization, built on ADLS Gen2
- **Workspaces**: Collaborative containers for all Fabric items (Lakehouses, Warehouses, Pipelines, Reports)
- **Capacity-based licensing**: Compute is shared across all workload types within a capacity

---

## What is a Fabric Data Warehouse?

A Fabric Data Warehouse is a fully managed SQL analytics engine within Fabric. It differs from other Fabric storage options:

| Feature | Fabric Data Warehouse | Fabric Lakehouse (SQL Endpoint) |
|---------|----------------------|-------------------------------|
| **T-SQL support** | Full DML (INSERT, UPDATE, DELETE, MERGE) | Read-only T-SQL queries |
| **Stored procedures** | Yes | No |
| **Copy Data support** | Yes (via pipelines) | No (use notebooks instead) |
| **Storage format** | Managed Delta/Parquet on OneLake | Delta/Parquet on OneLake |
| **Best for** | Traditional SQL warehouse workloads | Spark-first or exploration workloads |

In this training we use the **Data Warehouse** because we need stored procedures, Copy Data pipeline activities, and full T-SQL DML capabilities.

---

## Module Overview

| # | Module | Description | Est. Time |
|---|--------|-------------|-----------|
| 1 | [Introduction](01-introduction.md) | Business scenario, architecture, learning objectives | 15 min |
| 2 | [Prerequisites and Setup](02-prerequisites-and-setup.md) | Fabric workspace, Lakehouse, Warehouse, Python setup | 30 min |
| 3 | [Data Generation and Upload](03-data-generation-and-upload.md) | Generate synthetic data and upload CSVs to OneLake | 20 min |
| 4 | [Warehouse Creation and Schemas](04-warehouse-creation-and-schemas.md) | Create Bronze, Silver, and Gold schemas | 10 min |
| 5 | [Bronze Layer Ingestion](05-bronze-layer-ingestion.md) | Create Bronze tables and load data with Copy Data activities | 25 min |
| 6 | [Silver Layer Transformations](06-silver-layer-transformations.md) | Cleansing, type casting, validation stored procedures | 45 min |
| 7 | [Gold Layer Analytics Model](07-gold-layer-analytics-model.md) | Star schema design, dimension and fact table loading | 40 min |
| 8 | [Pipeline Orchestration](08-pipeline-orchestration.md) | Build and test a Fabric Data Pipeline | 30 min |
| 9 | [Validation and Testing](09-validation-and-testing.md) | Layer-by-layer data quality verification | 20 min |
| 10 | [Next Steps and Extensions](10-next-steps-and-extensions.md) | Power BI, incremental loads, CI/CD, advanced topics | 15 min |

**Total estimated time: ~4 hours**

---

## Summary

You now understand the business scenario (Contoso Steel), the architecture (medallion), and the scope of what you will build across all ten modules. Each module builds on the previous one, so working through them in order is recommended.

---

**Next Module:** [Module 2: Prerequisites and Setup](02-prerequisites-and-setup.md)
