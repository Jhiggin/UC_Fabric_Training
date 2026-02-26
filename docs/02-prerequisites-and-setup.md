# Module 2: Prerequisites and Setup

## What You'll Learn

- What resources you need before starting the training
- How to create a Fabric workspace, Lakehouse, and Data Warehouse
- How to set up Python for the data generator
- How to verify everything is working

---

## Prerequisites Checklist

Before proceeding, confirm you have the following:

- [ ] **Microsoft Fabric capacity** -- either a [free trial](https://learn.microsoft.com/en-us/fabric/get-started/fabric-trial) (60 days) or a paid capacity (F2 or higher)
- [ ] **A Fabric-enabled workspace** -- the workspace must be assigned to a Fabric capacity
- [ ] **Python 3.8+** -- required only if you want to generate fresh data (you can skip this and use the provided sample CSVs)
- [ ] **Basic T-SQL knowledge** -- familiarity with SELECT, INSERT, JOIN, stored procedures, and common functions
- [ ] **A modern web browser** -- Edge or Chrome recommended for the Fabric portal

---

## Step 1: Create a Fabric Workspace

A workspace is the top-level container for all Fabric items. Everything you create in this training lives inside a single workspace.

1. Navigate to [https://app.fabric.microsoft.com](https://app.fabric.microsoft.com)
2. Sign in with your Microsoft account
3. In the left navigation pane, click **Workspaces**
4. Click **+ New workspace**
5. Enter a name such as `Steel Manufacturing Training`
6. Expand **Advanced** and confirm the workspace is assigned to a Fabric capacity (Trial or Premium)
7. Click **Apply**

> **Tip:** If you do not see a capacity option, your tenant administrator may need to enable Fabric or assign a capacity. See [Microsoft's capacity documentation](https://learn.microsoft.com/en-us/fabric/admin/capacity-settings) for details.

---

## Step 2: Create a Lakehouse

The Lakehouse provides the OneLake storage location where you will upload CSV files. The Data Pipeline will copy data from this location into the Data Warehouse using **Copy Data** activities.

1. Open your workspace (`Steel Manufacturing Training`)
2. Click **+ New item**
3. Select **Lakehouse**
4. Name it `steel_lakehouse`
5. Click **Create**
6. Once created, you will see a **Files** section in the left panel -- this is where CSVs will go

You do not need to create tables in the Lakehouse. It is used purely as a file staging area.

---

## Step 3: Create a Data Warehouse

The Data Warehouse is where all schemas, tables, stored procedures, and pipelines will be built.

1. Return to your workspace
2. Click **+ New item**
3. Select **Warehouse**
4. Name it `steel_warehouse`
5. Click **Create**
6. A SQL query editor will open -- this is where you will run all SQL scripts

> **Note:** The Warehouse and Lakehouse are separate items but share the same OneLake storage layer. The Data Pipeline's Copy Data activity can reference Lakehouse files directly through the Fabric workspace.

---

## Step 4: Set Up Python Environment (Optional)

This step is only required if you want to generate a full-sized data set. If you prefer to use the provided [sample-data/](../sample-data/) files, skip to Step 5.

### 4a. Create a Virtual Environment

```bash
cd src/data-generation
python -m venv .venv
```

### 4b. Activate the Virtual Environment

**macOS / Linux:**
```bash
source .venv/bin/activate
```

**Windows:**
```cmd
.venv\Scripts\activate
```

### 4c. Install Dependencies

```bash
pip install -r requirements.txt
```

The `requirements.txt` file contains:

```
pandas>=2.0.0
numpy>=1.24.0
Faker>=18.0.0
```

### 4d. Verify Installation

```bash
python -c "import pandas; import numpy; import faker; print('All packages installed successfully')"
```

---

## Step 5: Verify Your Setup

Use this checklist to confirm everything is ready:

- [ ] Fabric workspace exists and is assigned to a capacity
- [ ] Lakehouse (`steel_lakehouse`) is created inside the workspace
- [ ] Data Warehouse (`steel_warehouse`) is created inside the workspace
- [ ] You can open the Warehouse SQL editor and run `SELECT 1 AS test;` successfully
- [ ] (Optional) Python virtual environment is activated and packages are installed

---

## Troubleshooting Common Issues

### "I don't see Warehouse as an option when creating a new item"

Your workspace may not be assigned to a Fabric capacity. Go to **Workspace Settings > License** and verify a Fabric capacity is selected.

### "My Fabric trial has expired"

Free trials last 60 days. You will need to either start a new trial (if eligible) or provision a paid Fabric capacity. An F2 capacity is sufficient for this training.

### "Copy Data activity fails with a permission error"

Ensure the Lakehouse and Warehouse are in the **same workspace**. Cross-workspace access requires additional configuration.

### "Python package installation fails"

Verify you are running Python 3.8 or later (`python --version`). If using a corporate environment, you may need to configure a proxy: `pip install --proxy http://your-proxy:port -r requirements.txt`.

### "I cannot find the Fabric portal"

Navigate to [https://app.fabric.microsoft.com](https://app.fabric.microsoft.com). Fabric is accessed through the browser; there is no desktop application.

---

## Summary

You now have a Fabric workspace containing a Lakehouse (for staging files) and a Data Warehouse (for running SQL). If you set up Python, you are ready to generate data in the next module. If not, you can use the sample CSVs provided in this repository.

---

**Next Module:** [Module 3: Data Generation and Upload](03-data-generation-and-upload.md)
