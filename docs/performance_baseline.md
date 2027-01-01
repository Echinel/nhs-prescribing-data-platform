# Performance baseline: September 2026

Measured locally with Docker on a laptop. Single run of each step.

| Step | Rows | Seconds |
| --- | --- | --- |
| Staging (CSV to Parquet) | 18,386,869 | 190.6 |
| Curated (star schema) | 18,386,867 | 154.1 |
| Load dimensions to SQL Server | five tables | 7.1 |
| Load fact to SQL Server | 18,386,867 | 185.0 |
| **Total of timed steps** | | **536.8 (about 9 minutes)** |

Not included: download, container and Spark start-up, and the partition switch.

## Warehouse storage

`dw.fact_prescribing` (clustered columnstore): 276,312 KB reserved, about 270 MB for one month.

## Reconciliation

| Measure | Source | Warehouse |
| --- | --- | --- |
| Source rows | 18,386,869 | 18,386,869 (in 18,386,867 fact rows) |
| Items | 110,516,542 | 110,516,542 |
| Net Ingredient Cost | 1,038,346,745.30 | 1,038,346,745.30 |
| Actual Cost | 997,667,357.55 | 997,667,357.55 |
