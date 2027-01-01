"""Profile one month of the NHS English Prescribing Dataset (EPD with SNOMED code)."""
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

CSV_PATH = "/app/data/raw/epd_snomed_202609.csv"
PARQUET_PATH = "/app/data/sample/epd_202609_parquet"

KEY = ["YEAR_MONTH", "PRACTICE_CODE", "BNF_PRESENTATION_CODE", "SNOMED_CODE", "QUANTITY"]
MEASURES = ["ITEMS", "TOTAL_QUANTITY", "NIC", "ACTUAL_COST"]

spark = SparkSession.builder.appName("profile_epd").getOrCreate()
spark.sparkContext.setLogLevel("WARN")

# 1. Read every column as text, so nothing is silently changed, then save as Parquet.
#    Parquet is much faster to query than CSV.
(spark.read.option("header", True).option("escape", '"').csv(CSV_PATH)
      .write.mode("overwrite").parquet(PARQUET_PATH))
df = spark.read.parquet(PARQUET_PATH)

# 2. Structure: which columns did we actually receive?
print("\n=== COLUMNS ===")
for name in df.columns:
    print(name)

missing = [c for c in KEY + MEASURES if c not in df.columns]
if missing:
    raise SystemExit(f"Expected columns not found: {missing}. Compare with the list above.")

total_rows = df.count()
print(f"\n=== ROW COUNT ===\n{total_rows:,}")

print("\n=== SAMPLE ROWS ===")
df.show(5, truncate=False, vertical=True)

# 3. Completeness: empty values in every column.
print("=== EMPTY VALUES PER COLUMN ===")
empty = df.select([
    F.count(F.when(F.col(c).isNull() | (F.trim(F.col(c)) == ""), 1)).alias(c)
    for c in df.columns
]).first().asDict()
for name, count in empty.items():
    print(f"{name}: {count:,}")

# 4. Consistency: the file should contain one reporting month.
print("\n=== REPORTING MONTHS ===")
df.groupBy("YEAR_MONTH").count().show()

# 5. Grain: does the proposed key identify exactly one row?
def test_key(columns):
    repeated = df.groupBy(columns).count().filter("count > 1")
    print(f"{columns}\n  repeated keys: {repeated.count():,}")

print("=== GRAIN TEST ===")
test_key(KEY[:-1])   # without QUANTITY
test_key(KEY)        # the proposed grain

# 6. Validity: can the measures be read as numbers?
numbers = df
for c in ["QUANTITY"] + MEASURES:
    numbers = numbers.withColumn(c + "_N", F.col(c).try_cast("decimal(20,6)"))

print("\n=== VALUES THAT ARE NOT NUMBERS, AND NEGATIVE VALUES ===")
for c in ["QUANTITY"] + MEASURES:
    bad = numbers.filter(F.col(c).isNotNull() & F.col(c + "_N").isNull()).count()
    negative = numbers.filter(F.col(c + "_N") < 0).count()
    print(f"{c}: not numeric = {bad:,}, negative = {negative:,}")

# 7. Calculation rule: TOTAL_QUANTITY = QUANTITY x ITEMS
wrong = numbers.filter(
    F.abs(F.col("TOTAL_QUANTITY_N") - F.col("QUANTITY_N") * F.col("ITEMS_N")) > 0.001
).count()
print(f"\n=== CALCULATION RULE ===\nrows that break it: {wrong:,}")

# 8. Control totals: later layers must reconcile to these.
print("\n=== CONTROL TOTALS ===")
numbers.select([F.sum(c + "_N").alias(c) for c in MEASURES]).show(truncate=False)

spark.stop()