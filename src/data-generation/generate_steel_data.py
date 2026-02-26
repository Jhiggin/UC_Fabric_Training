"""Generate synthetic steel manufacturing data with intentional quality issues."""

import argparse
import os
import random
from datetime import timedelta

import numpy as np
import pandas as pd
from faker import Faker

from config import (
    CUSTOMER_NAMES,
    DATA_VOLUMES,
    DATE_END,
    DATE_START,
    DEFAULT_OUTPUT_DIR,
    DEFECT_TYPES,
    EQUIPMENT_TYPES,
    FURNACE_IDS,
    ORDER_STATUSES,
    PRIORITY_LEVELS,
    PRODUCT_TYPES,
    QUALITY_ISSUES,
    SEED,
    SEVERITY_LEVELS,
    SHIFTS,
    STEEL_GRADES,
    TEST_TYPES,
)

fake = Faker()
Faker.seed(SEED)
random.seed(SEED)
np.random.seed(SEED)


# ---------------------------------------------------------------------------
# Helper utilities
# ---------------------------------------------------------------------------

def random_datetime(start, end):
    """Return a random datetime between start and end."""
    delta = end - start
    random_seconds = random.randint(0, int(delta.total_seconds()))
    return start + timedelta(seconds=random_seconds)


def maybe_mixed_date(dt, rate=QUALITY_ISSUES["mixed_date_format_rate"]):
    """Return date string in ISO or MM/DD/YYYY format based on injection rate."""
    if random.random() < rate:
        return dt.strftime("%m/%d/%Y")
    return dt.strftime("%Y-%m-%d")


def maybe_mixed_datetime(dt, rate=QUALITY_ISSUES["mixed_date_format_rate"]):
    """Return datetime string with possibly mixed date portion."""
    if random.random() < rate:
        return dt.strftime("%m/%d/%Y %H:%M:%S")
    return dt.strftime("%Y-%m-%d %H:%M:%S")


def maybe_null(value, rate=QUALITY_ISSUES["null_rate"]):
    """Return None at the given rate, otherwise return value."""
    if random.random() < rate:
        return None
    return value


def maybe_trailing_whitespace(value, rate=QUALITY_ISSUES["trailing_whitespace_rate"]):
    """Append trailing whitespace at the given rate."""
    if random.random() < rate:
        return value + "  "
    return value


def random_case(value, rate=QUALITY_ISSUES["inconsistent_case_rate"]):
    """Randomly change casing at the given rate."""
    if random.random() < rate:
        choice = random.choice(["upper", "lower", "title"])
        if choice == "upper":
            return value.upper()
        elif choice == "lower":
            return value.lower()
        else:
            return value.title()
    return value


# ---------------------------------------------------------------------------
# Data generators
# ---------------------------------------------------------------------------

def generate_production_runs(n):
    """Generate production_runs data with quality issues."""
    print(f"  Generating production_runs ({n} rows)...")
    rows = []
    for i in range(n):
        start = random_datetime(DATE_START, DATE_END)
        duration_hours = random.uniform(2, 12)
        end = start + timedelta(hours=duration_hours)

        heat_id = f"HT-{start.strftime('%Y%m%d')}-{i:04d}"
        furnace_id = random.choice(FURNACE_IDS)
        steel_grade = random.choice(STEEL_GRADES)
        steel_grade = random_case(steel_grade)
        target_temp = random.randint(1400, 1800)
        actual_temp = target_temp + random.randint(-50, 50)
        operator_id = f"OP-{random.randint(100, 999)}"
        shift = maybe_trailing_whitespace(random.choice(SHIFTS))
        batch_weight = round(random.uniform(20, 200), 1)
        energy = maybe_null(round(random.uniform(5000, 50000), 1))
        scrap_pct = maybe_null(round(random.uniform(0.5, 8.0), 2))

        rows.append({
            "heat_id": heat_id,
            "furnace_id": furnace_id,
            "start_time": maybe_mixed_datetime(start),
            "end_time": maybe_mixed_datetime(end),
            "steel_grade": steel_grade,
            "target_temp_celsius": target_temp,
            "actual_temp_celsius": actual_temp,
            "operator_id": operator_id,
            "shift": shift,
            "batch_weight_tons": batch_weight,
            "energy_kwh": energy,
            "scrap_percentage": scrap_pct,
        })

    return pd.DataFrame(rows)


def generate_quality_inspections(n, valid_heat_ids):
    """Generate quality_inspections data with quality issues."""
    print(f"  Generating quality_inspections ({n} rows)...")
    orphan_rate = QUALITY_ISSUES["orphan_fk_rate"]
    rows = []
    for i in range(n):
        inspection_id = f"QI-{i:06d}"

        if random.random() < orphan_rate:
            heat_id = f"HT-99990101-{random.randint(9000, 9999):04d}"
        else:
            heat_id = random.choice(valid_heat_ids)

        test_type = maybe_trailing_whitespace(random.choice(TEST_TYPES))
        target_value = round(random.uniform(50, 1000), 2)
        measurement = maybe_null(round(target_value + random.uniform(-50, 50), 2))
        result = random_case(random.choice(["PASS", "FAIL"]))
        inspector = fake.name()
        ts = random_datetime(DATE_START, DATE_END)

        rows.append({
            "inspection_id": inspection_id,
            "heat_id": heat_id,
            "test_type": test_type,
            "measurement": measurement,
            "target_value": target_value,
            "result": result,
            "inspector": inspector,
            "event_timestamp": ts.strftime("%Y-%m-%d %H:%M:%S"),
        })

    return pd.DataFrame(rows)


def generate_equipment_sensors(n):
    """Generate equipment_sensors data with quality issues."""
    print(f"  Generating equipment_sensors ({n} rows)...")
    dup_rate = QUALITY_ISSUES["duplicate_rate"]
    oor_rate = QUALITY_ISSUES["out_of_range_rate"]

    equipment_ids = []
    for prefix, _ in EQUIPMENT_TYPES.items():
        for j in range(1, 4):
            equipment_ids.append(f"{prefix}-{j:02d}")

    sensor_ids = [f"SEN-{s:04d}" for s in range(1, 201)]

    rows = []
    i = 0
    while i < n:
        sensor_id = random.choice(sensor_ids)
        equipment_id = random.choice(equipment_ids)
        eq_prefix = equipment_id.split("-")[0]
        ranges = EQUIPMENT_TYPES[eq_prefix]

        reading_time = random_datetime(DATE_START, DATE_END)
        reading_time_str = reading_time.strftime("%Y-%m-%d %H:%M:%S")

        if random.random() < oor_rate:
            temperature = round(random.uniform(2000, 3000), 1)
        else:
            temperature = round(random.uniform(*ranges["temperature"]), 1)

        if random.random() < oor_rate:
            pressure = round(random.uniform(-5.0, -0.1), 2)
        else:
            pressure = round(random.uniform(*ranges["pressure"]), 2)

        if random.random() < oor_rate:
            vibration = round(random.uniform(100, 200), 2)
        else:
            vibration = round(random.uniform(*ranges["vibration"]), 2)

        power_draw = round(random.uniform(*ranges["power_draw"]), 1)
        coolant_flow = maybe_null(round(random.uniform(*ranges["coolant_flow"]), 1))
        status = random_case(random.choice(["Normal", "Warning", "Critical"]))

        row = {
            "sensor_id": sensor_id,
            "equipment_id": equipment_id,
            "reading_time": reading_time_str,
            "temperature": temperature,
            "pressure": pressure,
            "vibration": vibration,
            "power_draw": power_draw,
            "coolant_flow": coolant_flow,
            "status": status,
        }
        rows.append(row)
        i += 1

        # Inject duplicate rows
        if random.random() < dup_rate and i < n:
            rows.append(row.copy())
            i += 1

    return pd.DataFrame(rows[:n])


def generate_material_inventory(n):
    """Generate material_inventory data with quality issues."""
    print(f"  Generating material_inventory ({n} rows)...")
    material_types = [
        "Scrap Metal", "Iron Ore", "Alloy - Chromium", "Alloy - Nickel",
        "Alloy - Molybdenum", "Alloy - Manganese", "Limestone", "Coke",
        "Ferrosilicon", "Aluminum Wire",
    ]
    suppliers = [
        "Global Metals Inc.", "Pacific Steel Supply", "Midwest Alloys Corp.",
        "Atlantic Raw Materials", "Summit Mining Co.", "Rio Ferro Ltd.",
        "Nordic Minerals AB", "Great Lakes Scrap Co.",
    ]

    rows = []
    for i in range(n):
        material_id = f"MAT-{i:05d}"
        material_type = random.choice(material_types)
        quantity_kg = round(random.uniform(500, 100000), 1)
        supplier = maybe_trailing_whitespace(random.choice(suppliers))
        received = random_datetime(DATE_START, DATE_END)
        received_date = maybe_mixed_date(received)
        lot_number = f"LOT-{random.randint(10000, 99999)}"
        grade = random.choice(STEEL_GRADES + ["N/A", "Industrial"])
        cost_per_kg = maybe_null(round(random.uniform(0.5, 25.0), 2))

        rows.append({
            "material_id": material_id,
            "material_type": material_type,
            "quantity_kg": quantity_kg,
            "supplier": supplier,
            "received_date": received_date,
            "lot_number": lot_number,
            "grade": grade,
            "cost_per_kg": cost_per_kg,
        })

    return pd.DataFrame(rows)


def generate_defect_records(n, valid_heat_ids):
    """Generate defect_records data with quality issues."""
    print(f"  Generating defect_records ({n} rows)...")
    orphan_rate = QUALITY_ISSUES["orphan_fk_rate"]
    locations = [
        "Top Surface", "Bottom Surface", "Left Edge", "Right Edge",
        "Center", "Head End", "Tail End", "Cross Section",
    ]

    rows = []
    for i in range(n):
        defect_id = f"DEF-{i:06d}"

        if random.random() < orphan_rate:
            heat_id = f"HT-99990101-{random.randint(9000, 9999):04d}"
        else:
            heat_id = random.choice(valid_heat_ids)

        defect_type = random_case(random.choice(DEFECT_TYPES))
        severity = random_case(random.choice(SEVERITY_LEVELS))
        location = maybe_trailing_whitespace(random.choice(locations))
        detected_by = random.choice(["Visual", "Ultrasonic", "Magnetic Particle", "X-Ray", "Automated Scanner"])
        ts = random_datetime(DATE_START, DATE_END)

        rows.append({
            "defect_id": defect_id,
            "heat_id": heat_id,
            "defect_type": defect_type,
            "severity": severity,
            "location": location,
            "detected_by": detected_by,
            "event_timestamp": ts.strftime("%Y-%m-%d %H:%M:%S"),
        })

    return pd.DataFrame(rows)


def generate_production_orders(n):
    """Generate production_orders data with quality issues."""
    print(f"  Generating production_orders ({n} rows)...")
    rows = []
    for i in range(n):
        order_id = f"ORD-{i:06d}"
        customer = random.choice(CUSTOMER_NAMES)
        product_type = random.choice(PRODUCT_TYPES)
        quantity_tons = round(random.uniform(10, 5000), 1)
        order_date_dt = random_datetime(DATE_START, DATE_END)
        due_date_dt = order_date_dt + timedelta(days=random.randint(14, 120))
        order_date = maybe_mixed_date(order_date_dt)
        due_date = maybe_mixed_date(due_date_dt)
        priority = random_case(random.choice(PRIORITY_LEVELS))
        status = random_case(random.choice(ORDER_STATUSES))

        rows.append({
            "order_id": order_id,
            "customer": customer,
            "product_type": product_type,
            "quantity_tons": quantity_tons,
            "order_date": order_date,
            "due_date": due_date,
            "priority": priority,
            "status": status,
        })

    return pd.DataFrame(rows)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(
        description="Generate synthetic steel manufacturing data with quality issues."
    )
    parser.add_argument(
        "--output-dir",
        default=os.path.join(os.path.dirname(__file__), DEFAULT_OUTPUT_DIR),
        help="Directory to write CSV files (default: ../../data relative to script)",
    )
    args = parser.parse_args()

    output_dir = os.path.abspath(args.output_dir)
    os.makedirs(output_dir, exist_ok=True)
    print(f"Output directory: {output_dir}\n")

    # --- Production Runs ---
    df_runs = generate_production_runs(DATA_VOLUMES["production_runs"])
    valid_heat_ids = df_runs["heat_id"].tolist()

    # --- Quality Inspections ---
    df_inspections = generate_quality_inspections(
        DATA_VOLUMES["quality_inspections"], valid_heat_ids
    )

    # --- Equipment Sensors ---
    df_sensors = generate_equipment_sensors(DATA_VOLUMES["equipment_sensors"])

    # --- Material Inventory ---
    df_inventory = generate_material_inventory(DATA_VOLUMES["material_inventory"])

    # --- Defect Records ---
    df_defects = generate_defect_records(
        DATA_VOLUMES["defect_records"], valid_heat_ids
    )

    # --- Production Orders ---
    df_orders = generate_production_orders(DATA_VOLUMES["production_orders"])

    # --- Write to CSV ---
    datasets = {
        "production_runs": df_runs,
        "quality_inspections": df_inspections,
        "equipment_sensors": df_sensors,
        "material_inventory": df_inventory,
        "defect_records": df_defects,
        "production_orders": df_orders,
    }

    print("\nWriting CSV files...")
    for name, df in datasets.items():
        path = os.path.join(output_dir, f"{name}.csv")
        df.to_csv(path, index=False)
        print(f"  {name}.csv -> {len(df)} rows")

    print("\nData generation complete!")
    total = sum(len(df) for df in datasets.values())
    print(f"Total rows generated: {total:,}")


if __name__ == "__main__":
    main()
