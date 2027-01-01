"""Staging layer: clean one month of EPD data, quarantine bad rows, reconcile, publish.

Usage: spark-submit stage_epd.py 2026-09
"""
import json
import os
import shutil
import sys
import time

from pyspark import StorageLevel
from pyspark.sql import SparkSession, Window
from pyspark.sql import functions as F

EXPECTED = """YEAR_MONTH REGIONAL_OFFICE_NAME REGIONAL_OFFICE_CODE ICB_NAME ICB_CODE
PCO_NAME PCO_CODE PRACTICE_NAME PRACTICE_CODE ADDRESS_1 ADDRESS_2 ADDRESS_3 ADDRESS_4
POSTCODE BNF_CHEMICAL_SUBSTANCE_CODE BNF_CHEMICAL_SUBSTANCE BNF_PRESENTATION_CODE
BNF_PRESENTATION_NAME BNF_CHAPTER_PLUS_CODE QUANTITY ITEMS TOTAL_QUANTITY ADQ_USAGE
NIC ACTUAL_COST UNIDENTIFIED SNOMED_CODE""".lower().split()

NUMERIC = ["quantity", "items", "total_quantity", "adq_usage", "nic", "actual_cost"]
TOTALS = ["items", "total_quantity", "nic", "actual_cost"]
UNKNOWN_IF_BLANK = ["regional_office_code", "icb_code", "pco_code", "practice_code", "snomed_code"]
NULL_IF_DASH = ["address_1", "address_2", "address_3", "address_4", "postcode"]

month = sys.argv[1]
source = f"/app/data/raw/epd_snomed_{month.replace('-', '')}.csv"
final_dir = f"/app/data/staging/epd/month={month}"
temp_dir = f"/app/data/staging/_tmp/month={month}"
old_dir = f"/app/data/staging/_old/month={month}"
quarantine_dir = f"/app/data/quarantine/month={month}"
report_path = f"/app/data/reports/staging_{month}.json"

started = time.time()
spark = SparkSession.builder.appName(f"stage_epd_{month}").getOrCreate()
spark.sparkContext.setLogLevel("WARN")

# 1. Read as text and check the structure
raw = spark.read.option("header", True).option("escape", '"').csv(source)
raw = raw.toDF(*[c.strip().lower() for c in raw.columns])
if sorted(raw.columns) != sorted(EXPECTED):
    raise SystemExit(f"Schema check failed. Missing: {set(EXPECTED) - set(raw.columns)}, "
                     f"unexpected: {set(raw.columns) - set(EXPECTED)}")

# 2. Number exact duplicate rows (copy 1 is kept, later copies are quarantined)
same_row = Window.partitionBy(*raw.columns).orderBy(F.lit(1))
df = raw.withColumn("copy_number", F.row_number().over(same_row))

# 3. Standardise text, placeholders and data types
df = df.select(*[F.trim(F.col(c)).alias(c) for c in raw.columns], "copy_number")
for c in UNKNOWN_IF_BLANK:
    df = df.withColumn(c, F.when(F.col(c).isNull() | F.col(c).isin("", "-"), "Unknown")
                           .otherwise(F.col(c)))
for c in NULL_IF_DASH:
    df = df.withColumn(c, F.when(~F.col(c).isin("", "-"), F.col(c)))
for c in NUMERIC:
    df = df.withColumn(c, F.col(c).try_cast("decimal(20,6)"))

# 4. Quality rules
problems = [
    F.when(F.col("copy_number") > 1, "exact duplicate"),
    F.when(F.col("bnf_presentation_code").isNull(), "missing presentation code"),
    F.when(F.col("items") != F.floor("items"), "items is not a whole number"),
]
for c in NUMERIC:
    problems.append(F.when(F.col(c).isNull(), f"{c} missing or not numeric"))
    problems.append(F.when(F.col(c) < 0, f"{c} is negative"))

df = (df.withColumn("dq_reason", F.concat_ws("; ", *problems))
        .withColumn("dq_calculation_flag",
                    F.abs(F.col("total_quantity") - F.col("quantity") * F.col("items")) > 0.001)
        .drop("copy_number")
        .persist(StorageLevel.DISK_ONLY))

def control_totals(data):
    row = data.agg(F.count(F.lit(1)).alias("rows"),
                   *[F.sum(c).alias(c) for c in TOTALS]).first()
    return {k: str(v or 0) for k, v in row.asDict().items()}

source_totals = control_totals(df)
wrong_month = df.filter(~F.col("year_month").eqNullSafe(month)).count()
if wrong_month:
    raise SystemExit(f"{wrong_month:,} rows do not belong to {month}. Load stopped.")

# 5. Write to a temporary folder first
clean = (df.filter(F.col("dq_reason") == "")
           .drop("dq_reason")
           .withColumn("items", F.col("items").cast("long")))
clean.write.mode("overwrite").parquet(temp_dir)
df.filter(F.col("dq_reason") != "").write.mode("overwrite").parquet(quarantine_dir)

# 6. Reconcile what was written against the source
staged = control_totals(spark.read.parquet(temp_dir))
rejected = control_totals(spark.read.parquet(quarantine_dir))
checks = {}
for k in ["rows"] + TOTALS:
    difference = float(source_totals[k]) - float(staged[k]) - float(rejected[k])
    checks[k] = abs(difference) < 0.01

report = {
    "month": month,
    "source": source_totals,
    "staged": staged,
    "quarantined": rejected,
    "calculation_flags": spark.read.parquet(temp_dir).filter("dq_calculation_flag").count(),
    "reconciled": all(checks.values()),
    "checks": checks,
    "seconds": round(time.time() - started, 1),
}
os.makedirs(os.path.dirname(report_path), exist_ok=True)
with open(report_path, "w") as f:
    json.dump(report, f, indent=2)
print(json.dumps(report, indent=2))

if not report["reconciled"]:
    raise SystemExit("Reconciliation failed. The month was not published.")

# 7. Publish: replace only this month, keeping the old copy until the new one is in place
os.makedirs(os.path.dirname(final_dir), exist_ok=True)
shutil.rmtree(old_dir, ignore_errors=True)
if os.path.exists(final_dir):
    os.makedirs(os.path.dirname(old_dir), exist_ok=True)
    os.rename(final_dir, old_dir)
os.rename(temp_dir, final_dir)
shutil.rmtree(old_dir, ignore_errors=True)
print(f"Published {final_dir}")
spark.stop()