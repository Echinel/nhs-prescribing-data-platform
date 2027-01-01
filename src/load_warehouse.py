"""Load one month of curated Parquet into SQL Server.

Usage: spark-submit load_warehouse.py 2026-09
"""
import os
import sys
import time

from pyspark.sql import SparkSession
from pyspark.sql import functions as F

month = sys.argv[1]
base = "/app/data/curated"
url = ("jdbc:sqlserver://sqlserver:1433;databaseName=nhs_prescribing;"
       "encrypt=true;trustServerCertificate=true;useBulkCopyForBatchInsert=true")

spark = SparkSession.builder.appName(f"load_{month}").getOrCreate()
spark.sparkContext.setLogLevel("WARN")


def write(data, table, truncate="false"):
    started = time.time()
    (data.write.format("jdbc")
         .option("url", url)
         .option("dbtable", table)
         .option("user", "sa")
         .option("password", os.environ["MSSQL_SA_PASSWORD"])
         .option("driver", "com.microsoft.sqlserver.jdbc.SQLServerDriver")
         .option("truncate", truncate)      # true empties the table but keeps its design
         .option("batchsize", 200000)
         .mode("overwrite")
         .save())
    print(f"Loaded {table} in {time.time() - started:.1f} seconds")


for name in ["date", "practice", "organisation", "geography", "medicine"]:
    # Dimensions go to staging tables; SQL then merges them into the real ones
    write(spark.read.parquet(f"{base}/dim_{name}/month={month}"), f"dw.stg_dim_{name}")

fact = spark.read.parquet(f"{base}/fact_prescribing/month={month}")
columns = ["date_key", "practice_key", "organisation_key", "geography_key", "medicine_key"]
decimals = ["quantity", "total_quantity", "adq_usage", "nic", "actual_cost"]
fact = fact.select(
    *columns,
    F.col("quantity").cast("decimal(20,6)"),
    "items",
    *[F.col(c).cast("decimal(20,6)") for c in decimals[1:]],
    "source_rows",
)
write(fact.coalesce(4), "dw.fact_load", truncate="true")
spark.stop()