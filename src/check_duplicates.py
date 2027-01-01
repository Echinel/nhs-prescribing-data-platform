from functools import reduce
from pyspark.sql import SparkSession, functions as F

KEY = ["YEAR_MONTH", "PRACTICE_CODE", "BNF_PRESENTATION_CODE", "SNOMED_CODE", "QUANTITY"]

spark = SparkSession.builder.getOrCreate()
spark.sparkContext.setLogLevel("WARN")
df = spark.read.parquet("/app/data/sample/epd_202609_parquet")

repeated = df.groupBy(KEY).count().filter("count > 1").collect()
# eqNullSafe lets two empty values match each other
matches = [reduce(lambda a, b: a & b, [F.col(c).eqNullSafe(r[c]) for c in KEY]) for r in repeated]
df.filter(reduce(lambda a, b: a | b, matches)).show(20, truncate=False, vertical=True)
spark.stop()