"""Configuration constants for steel manufacturing data generation."""

from datetime import datetime

# Random seed for reproducibility
SEED = 42

# Date range for generated data
DATE_START = datetime(2024, 1, 1)
DATE_END = datetime(2024, 12, 31)

# Output directory (relative to this file by default)
DEFAULT_OUTPUT_DIR = "../../data"

# --- Data Volumes ---
DATA_VOLUMES = {
    "production_runs": 2000,
    "quality_inspections": 8000,
    "equipment_sensors": 50000,
    "material_inventory": 500,
    "defect_records": 1200,
    "production_orders": 300,
}

# --- Steel Manufacturing Constants ---
STEEL_GRADES = [
    "304L", "316L", "410", "420", "430",
    "2205", "17-4PH", "A36", "4140", "1018",
]

FURNACE_IDS = ["EAF-01", "EAF-02", "BOF-01", "BOF-02", "AOD-01", "IF-01"]

EQUIPMENT_TYPES = {
    "EAF": {
        "temperature": (1500, 1800),
        "pressure": (1.0, 3.0),
        "vibration": (2.0, 15.0),
        "power_draw": (20000, 50000),
        "coolant_flow": (100, 500),
    },
    "BOF": {
        "temperature": (1600, 1750),
        "pressure": (1.5, 4.0),
        "vibration": (5.0, 20.0),
        "power_draw": (5000, 15000),
        "coolant_flow": (200, 600),
    },
    "AOD": {
        "temperature": (1550, 1700),
        "pressure": (0.5, 2.5),
        "vibration": (3.0, 12.0),
        "power_draw": (10000, 30000),
        "coolant_flow": (150, 450),
    },
    "IF": {
        "temperature": (1100, 1400),
        "pressure": (0.5, 2.0),
        "vibration": (1.0, 8.0),
        "power_draw": (8000, 25000),
        "coolant_flow": (80, 350),
    },
}

DEFECT_TYPES = [
    "Surface Crack", "Inclusion", "Porosity", "Segregation",
    "Decarburization", "Scale", "Lamination", "Edge Crack",
]

SEVERITY_LEVELS = ["Minor", "Moderate", "Major", "Critical"]

SHIFTS = ["Day", "Swing", "Night"]

# --- Quality Issue Injection Rates ---
QUALITY_ISSUES = {
    "null_rate": 0.03,
    "duplicate_rate": 0.02,
    "mixed_date_format_rate": 0.05,
    "inconsistent_case_rate": 0.10,
    "out_of_range_rate": 0.02,
    "orphan_fk_rate": 0.01,
    "trailing_whitespace_rate": 0.05,
}

# --- Business Constants ---
CUSTOMER_NAMES = [
    "Contoso Automotive",
    "Fabrikam Construction",
    "Northwind Appliances",
    "Adventure Works Heavy Equipment",
    "Wide World Importers Steel Dist.",
    "Tailspin Toys Manufacturing",
    "Woodgrove Industrial",
    "Alpine Ski House Equipment",
    "Proseware Marine",
    "Datum Pipeline Co.",
]

PRODUCT_TYPES = [
    "Hot Rolled Coil", "Cold Rolled Sheet", "Plate", "Structural Beam",
    "Wire Rod", "Rebar", "Pipe", "Rail",
]

TEST_TYPES = [
    "Tensile Strength", "Hardness", "Impact Test", "Chemical Composition",
    "Dimensional Check", "Surface Inspection", "Ultrasonic Test",
    "Magnetic Particle",
]

# --- Production Order Constants ---
PRIORITY_LEVELS = ["High", "Medium", "Low"]
ORDER_STATUSES = ["Open", "In Progress", "Complete", "Cancelled"]
