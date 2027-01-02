# NHS Prescribing Data Platform

A data engineering pipeline for the NHS English Prescribing Dataset (EPD) with SNOMED code: about 18 million rows a month, cleaned, reconciled and modelled for analysis.

MedInsight Analytics Ltd. is a fictional client used to frame the project. The data is real and public.

**Status:** the local pipeline is built with September and October 2026. The Azure deployment is the next stage.

## Architecture

```mermaid
flowchart LR
    A[NHSBSA CSV] --> B[Raw files]
    B --> C[Staging Parquet<br/>PySpark]
    C --> D[Curated star schema<br/>PySpark]
    D --> E[SQL Server<br/>partitioned columnstore]
    C --> Q[Quarantine]
    E --> L[Load audit]
    E --> P[Power BI dashboard]
```

**Tools:** PySpark 4.1, SQL Server 2022, Power BI, Docker Compose, Bash, VS Code.

## What it does

- Stops the load if the source columns change.
- Quarantines invalid rows with a reason, and reconciles totals before publishing.
- Replaces one month at a time using partition switching, so reruns do not duplicate data.
- Keeps a history of practice details (type 2), with latest values in the dimension.
- Records each load with a file checksum and skips a file that is already loaded.

## Results

| Month | Fact rows | Items | Net Ingredient Cost (GBP) |
| --- | --- | --- | --- |
| 2026-09 | 18,386,867 | 110,516,542 | 1,038,346,745.30 |
| 2026-10 | 18,363,266 | 114,820,071 | 1,147,068,171.51 |

September processing took about 9 minutes from staging to warehouse on a laptop. Details are in [the performance baseline](docs/performance_baseline.md).

## Dashboard

Power BI imports summarised reporting views, not the 36.7 million fact rows.

![Overview](docs/images/dashboard_overview.png)
![Regions and organisations](docs/images/dashboard_regions.png)
![Medicines](docs/images/dashboard_medicines.png)
![Practices](docs/images/dashboard_practices.png)

**Finding:** Net Ingredient Cost rose by £108.7 million (10.5%) from September to October 2026. Influenza products accounted for about three quarters of that rise. Two months of data cannot show whether this is a seasonal pattern.

## What I learned from the data

- **The grain needs quantity.** Without it, 3,953,188 keys repeated in September; with it, only 2.
- **Missing values hide as placeholders.** Unidentified practices use `-`, which passes an empty-value check.
- **Descriptions change between months.** One practice had a postcode in September and none in October.

![Practice history query results](docs/images/practice_history.png)

## Data model

`fact_prescribing` holds one row per month, practice, organisation, region, medicine and quantity per item, with dimensions for date, practice, organisation, geography and medicine.

## Run it yourself

You need Docker Desktop, Git Bash, about 16 GB of RAM and enough disk space for files of several GB each.

1. Create `.env` in the project root with `MSSQL_SA_PASSWORD=<a strong password>`.
2. Download a month from the [NHSBSA dataset page](https://opendata.nhsbsa.net/dataset/english-prescribing-dataset-epd-with-snomed-code):

   ```bash
   mkdir -p data/raw
   bash scripts/download_month.sh 2026-09 "<CSV download link>"
   ```

3. Run the pipeline:

   ```bash
   bash scripts/run_month.sh 2026-09
   ```

4. Connect to `localhost,14333` as `sa` and query the `nhs_prescribing` database.
5. For the dashboard, run `sql/06_reporting_views.sql`, then open `powerbi/nhs_prescribing.pbix`.

## Project structure

| Folder | Contents |
| --- | --- |
| `src/` | PySpark jobs |
| `sql/` | Warehouse, merge, publish and audit scripts |
| `scripts/` | Download, load and run scripts |
| `powerbi/` | Dashboard and DAX measures |
| `docs/` | Requirements, profiling, performance and images |

## Limitations and next steps

- Detecting a republished file requires downloading it again.
- Deploy to Azure: Data Lake Storage, Data Factory, Azure SQL Database and Azure Monitor.
- Measure columnstore against a standard table.

## Data licence

Source: NHS Business Services Authority, English Prescribing Dataset with SNOMED code, under the Open Government Licence 3.0. NHSBSA Copyright 2026. No patient-identifiable data is used.