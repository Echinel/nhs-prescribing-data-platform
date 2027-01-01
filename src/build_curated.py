"""Curated layer: build the star schema for one month from staging.

Usage: spark-submit build_curated.py 2026-09
"""
import json
import os
import sys
import time

from pyspark import StorageLevel
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

MEASURES = ["items", "total_quantity", "adq_usage", "nic", "actual_cost"]

# dimension name: (business key columns, describing columns)
DIMENSIONS = {
    "practice": (["practice_code"],
                 ["practice_name", "address_1", "address_2", "address_3", "address_4", "postcode"]),
    "organisation": (["pco_code", "icb_code"], ["pco_name", "icb_name"]),
    "geography": (["regional_office_code"], ["regional_office_name"]),
    "medicine": (["bnf_presentation_code", "snomed_code"],
                 ["bnf_presentation_name", "bnf_chemical_substance_code",
                  "bnf_chemical_substance", "bnf_chapter_plus_code"]),
}

month = sys.argv[1]
base = "/app/data/curated"
report_path = f"/app/data/reports/curated_{month}.json"

started = time.time()
spark = SparkSession.builder.appName(f"curated_{month}").getOrCreate()
spark.sparkContext.setLogLevel("WARN")

staging = spark.read.parquet(f"/app/data/staging/epd/month={month}")

# Surrogate keys are hashes of the business keys, so a key is the same in every month
for name, (keys, _) in DIMENSIONS.items():
    staging = staging.withColumn(f"{name}_key", F.xxhash64(*keys))
staging = staging.withColumn("date_key", F.lit(int(month.replace("-", ""))))
staging.persist(StorageLevel.DISK_ONLY)

report = {"month": month, "dimensions": {}}

# 1. Dimensions: one row per business key
for name, (keys, attributes) in DIMENSIONS.items():
    key = f"{name}_key"
    grouped = staging.groupBy(key, *keys).agg(
        F.min(F.struct(*attributes)).alias("a"),
        F.count_distinct(F.struct(*attributes)).alias("versions"),
    )
    grouped.select(key, *keys, "a.*").write.mode("overwrite").parquet(f"{base}/dim_{name}/month={month}")
    dim = spark.read.parquet(f"{base}/dim_{name}/month={month}")
    rows = dim.count()
    report["dimensions"][name] = {
        "rows": rows,
        "duplicate_keys": rows - dim.select(key).distinct().count(),
        "keys_with_conflicting_descriptions": grouped.filter("versions > 1").count(),
    }

year, month_number = (int(part) for part in month.split("-"))
financial_year = year if month_number >= 4 else year - 1   # NHS year starts in April
spark.createDataFrame(
    [(year * 100 + month_number, month, year, month_number,
      f"{financial_year}/{(financial_year + 1) % 100:02d}")],
    ["date_key", "year_month", "year", "month_number", "financial_year"],
).write.mode("overwrite").parquet(f"{base}/dim_date/month={month}")

# 2. Fact: sum the measures at the agreed grain
grain = ["date_key", "practice_key", "organisation_key", "geography_key",
         "medicine_key", "quantity"]
fact_path = f"{base}/fact_prescribing/month={month}"
(staging.groupBy(grain)
        .agg(*[F.sum(c).alias(c) for c in MEASURES], F.count(F.lit(1)).alias("source_rows"))
        .write.mode("overwrite").parquet(fact_path))
fact = spark.read.parquet(fact_path)

# 3. Checks: totals, row counts and references
def totals(data, rows_expression):
    row = data.agg(rows_expression.alias("source_rows"),
                   *[F.sum(c).alias(c) for c in MEASURES]).first()
    return {k: float(v) for k, v in row.asDict().items()}

before = totals(staging, F.count(F.lit(1)))
after = totals(fact, F.sum("source_rows"))
report["fact_rows"] = fact.count()
report["rows_combined"] = int(before["source_rows"]) - report["fact_rows"]
report["totals_match"] = all(abs(before[k] - after[k]) < 0.01 for k in before)
report["orphan_rows"] = {
    name: fact.join(spark.read.parquet(f"{base}/dim_{name}/month={month}"), f"{name}_key", "left_anti").count()
    for name in DIMENSIONS
}
report["seconds"] = round(time.time() - started, 1)

os.makedirs(os.path.dirname(report_path), exist_ok=True)
with open(report_path, "w") as f:
    json.dump(report, f, indent=2)
print(json.dumps(report, indent=2))

duplicates = sum(d["duplicate_keys"] for d in report["dimensions"].values())
if not report["totals_match"] or duplicates or any(report["orphan_rows"].values()):
    raise SystemExit("Curated checks failed. Do not load this month into the database.")
spark.stop()