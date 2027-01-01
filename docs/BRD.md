# Business Requirements Document: NHS Prescribing Data Platform

DE-002 · MedInsight Analytics Ltd. · Version 0.2 (draft for review) · 1 January 2027 · Prepared by: Data Engineer

## 1. Summary

MedInsight Analytics needs an automated Azure platform that collects the monthly NHS English Prescribing Dataset (EPD), keeps its history, checks its quality and presents it as a model that analysts can query.

The work is a data engineering delivery. Success means that a new month, or a corrected one, can be loaded safely, repeatably and with evidence that the numbers match the source.

## 2. Business problem

| Problem | Effect on the business | What the platform must do |
| --- | --- | --- |
| Files are downloaded and loaded by hand | Delays and inconsistent loads | Automate detection and ingestion |
| Each month is very large | Spreadsheets and row-by-row scripts cannot cope | Use bulk and columnar processing |
| History is not managed | Trends are hard to trust, and months can be double counted | Keep history and make loads rerun-safe |
| Files can be incomplete, wrong or changed | Incorrect reporting | Validate, quarantine and reconcile |
| Manual processes do not scale | Effort grows with every month | Use repeatable cloud pipelines |

## 3. Objectives and success measures

| ID | Objective | Success measure |
| --- | --- | --- |
| BO1 | Automate monthly ingestion | A newly published month is loaded with no manual file handling |
| BO2 | Load incrementally | Only new or revised months are processed |
| BO3 | Protect loading integrity | Rerunning a load changes no totals |
| BO4 | Preserve history | Every loaded month and every source version is traceable |
| BO5 | Assure data quality | Row counts and measure totals reconcile, and exceptions are reported |
| BO6 | Serve analysis | Questions by month, practice, medicine, organisation and geography can be answered in SQL |
| BO7 | Operate and explain the platform | Failures are logged, and another engineer can run it from the documentation |

Numeric performance targets will be agreed after the first baseline measurements.

## 4. Stakeholders and users

| Role | Interest |
| --- | --- |
| Director of Data & Technology (sponsor) | Approves scope and accepts the delivery |
| Data Engineering Delivery Lead | Plans and reviews the work |
| Data Engineer | Designs, builds, tests and documents |
| Data analysts and BI developers | Query the curated data and build reports |
| Platform operator | Monitors runs and reprocesses months |

The organisation is fictional, so in practice you play the engineer and review on behalf of the other roles.

## 5. Scope

**In scope:** acquiring EPD with SNOMED code files; raw, staging and curated layers; incremental loading and controlled reprocessing; data quality checks and reports; a dimensional model; monitoring and logging; performance measurement; documentation; a dataset ready for Power BI.

**Out of scope:** live GP clinical systems; identifiable or individual patient data; clinical recommendations; prescription processing or pharmacy system integration; machine learning risk prediction; replacing NHSBSA publishing; a full enterprise reporting application.

**Proposed for this first release:** load three recent months at full detail, and design for any number of months. The volume can be increased after cost and storage have been measured.

## 6. Source data

These facts come from the [NHSBSA dataset page](https://opendata.nhsbsa.net/dataset/english-prescribing-dataset-epd-with-snomed-code), checked for this draft.

- The publisher adds about 17 million rows each month. One third-party tool puts a monthly CSV at about 7 GB; this is to be measured.
- Data is published monthly, typically around the 20th, about two months after the prescribing month. October 2026 was the latest month listed when checked.
- It covers prescriptions issued in primary care in England and dispensed in the community. This includes prescribers and organisations other than GP practices.
- It excludes dental prescribing and medicines supplied under Patient Group Directions.
- Published files can change. September 2026 was republished on 23 December 2026 to correct an overstatement of about 50,000 items and £2 million in Net Ingredient Cost.
- Codes and types can change. SNOMED\_CODE changed from numeric to text for files from November 2020 onwards, and column names differ between data dictionary versions (for example BNF\_CODE and BNF\_PRESENTATION\_CODE).
- The brief states that history starts in January 2014. The publisher places January 2014 to June 2025 in the retired dataset without SNOMED codes. The earliest SNOMED month must be confirmed, and combining the two datasets is not proposed for this release.
- The licence is Open Government Licence 3.0, and reuse requires an NHSBSA copyright attribution.

### Proposed business grain

One row per **prescribing month, practice, medicine presentation (BNF and SNOMED codes) and quantity per item**. Profiling September 2026 found only two repeated keys in 18,386,869 rows, both unidentified prescribing with different measures. Their measures are summed in the fact table.

## 7. Functional requirements

Priority uses Must, Should and Could.

| ID | Requirement | Priority | Accepted when |
| --- | --- | --- | --- |
| FR01 | Detect newly published and revised source files | Must | A new or changed file is identified without manual checking |
| FR02 | Store each original file unchanged, by reporting month and version | Must | Earlier versions remain after a republication |
| FR03 | Record file metadata: source address, reporting month, publication date, retrieval time, size, row count and checksum | Must | Every file has a complete control record |
| FR04 | Check the file structure before processing | Must | A missing, new or renamed column stops the load and is logged |
| FR05 | Standardise names, types, codes, dates and measures | Must | Staging matches the data dictionary |
| FR06 | Store staging data as Parquet, partitioned by reporting month | Must | One month can be read or rewritten alone |
| FR07 | Quarantine records that fail critical checks, with the reason | Must | Source rows equal staged plus quarantined rows, and any rows combined in the fact table are counted |
| FR08 | Build the fact and dimension tables | Must | Fact rows match the agreed grain and have valid dimension keys |
| FR09 | Load only new or revised months | Must | Loading one month leaves other months untouched |
| FR10 | Replace a revised month as a single controlled operation | Must | A failed replacement leaves the previous version available |
| FR11 | Keep history of changes to practices and organisations | Should | A past month shows the attributes that applied to it |
| FR12 | Log every run, step, status, duration and error | Must | A failure can be traced to a file and a step |
| FR13 | Produce a data quality report for each load | Must | Results of all checks are stored and queryable |
| FR14 | Alert the operator when a run fails | Should | A forced test failure raises an alert |
| FR15 | Provide reporting views for Power BI | Should | Core questions are answered without complex joins |
| FR16 | Build a Power BI report | Could | One report page reads the curated data |

## 8. Data quality rules

| ID | Check | Proposed rule | On failure |
| --- | --- | --- | --- |
| DQ01 | Schema | Expected columns are present | Stop the load |
| DQ02 | Reporting month | Every row matches the month of the file | Stop the load |
| DQ03 | Completeness | Month, practice code, presentation code and measures are present | Quarantine |
| DQ04 | Uniqueness | No exact duplicate rows; rows sharing a key with different measures are summed in the fact table | Quarantine exact duplicates and investigate |
| DQ05 | Validity | Measures are numeric and within rules confirmed by profiling | Quarantine |
| DQ06 | Calculation | Total quantity equals quantity multiplied by items | Flag |
| DQ07 | Referential integrity | Every fact row resolves to its dimensions | Use an Unknown member and flag |
| DQ08 | Reconciliation | Items, total quantity and both cost totals match between layers, and every row difference is explained | Do not publish the month |

Records that NHSBSA classifies as unidentified are genuine prescribing and stay in the totals.

## 9. Non-functional requirements

| ID | Area | Requirement |
| --- | --- | --- |
| NFR01 | Performance | Measure run time by step, and compare a full load with an incremental load |
| NFR02 | Reliability | Any failed run can be restarted safely |
| NFR03 | Security | Role-based access, managed identities where possible, and no secrets in GitHub |
| NFR04 | Cost | Set a budget alert before creating paid resources, and stop or pause unused compute |
| NFR05 | Maintainability | Code, pipeline definitions and SQL are version controlled |
| NFR06 | Reproducibility | A new user can follow the README and run the project |
| NFR07 | Governance | Document lineage and retention, attribute the source, and never attempt to identify patients |

## 10. Proposed solution approach

Flow: NHSBSA portal → Data Factory → Data Lake (raw) → Python/PySpark (staging and curated Parquet) → Azure SQL Database → SQL and Power BI.

| Component | Role | Reason |
| --- | --- | --- |
| Azure Data Factory | Ingestion and orchestration | Named in the brief; handles file copy, scheduling and retries |
| Azure Data Lake Storage Gen2 | Raw, staging and curated files | Low-cost storage with a folder structure suited to monthly partitions |
| Python and PySpark in Docker, developed in VS Code | Transformation and validation | Handles large files and can be tested locally before paying for cloud compute |
| Azure Databricks | Optional cloud execution | Decide after measuring local processing and pricing |
| Azure SQL Database | Dimensional model | Named in the brief; supports columnstore indexes and partitioning |
| Azure Monitor | Alerts and operational visibility | Meets monitoring requirements |
| GitHub | Version control and portfolio | Shows the work and its history |

The proposed model is FactPrescribing with DimDate, DimPractice, DimMedicine, DimOrganisation and DimGeography. Its measures are items, total quantity, Net Ingredient Cost and Actual Cost.

## 11. Assumptions, dependencies and risks

**Assumptions:** no Azure subscription exists yet, so development starts locally and an Azure free account is opened for the cloud stage; the project runs on a small personal budget; one developer with Docker, VS Code and pgAdmin. Azure SQL is managed from VS Code with the SQL Server extension, because pgAdmin works with PostgreSQL only.

**Dependencies:** availability of the NHSBSA portal, its data dictionary and the required Azure services and permissions.

| Risk | Mitigation |
| --- | --- |
| Large files slow down development | Build with a small sample, then run full months |
| Azure costs or database size limits are exceeded | Budget alert, three-month scope, measure before scaling |
| Source layout changes | Schema check before processing |
| A month is loaded twice | Control table, checksum and month replacement |
| A published month is revised | Versioned raw files and controlled reprocessing |
| Wrong grain inflates figures | Profile and prove the key before modelling |

## 12. Delivery plan

| Week | Phase | Main outputs | Deliverables |
| --- | --- | --- | --- |
| 1 | Discovery | BRD, data dictionary, profiling report | D01 |
| 2 | Architecture | Diagram and Azure resources | D02, D03 |
| 3 | Ingestion | Data Factory pipeline and raw layer | D04, D05 |
| 4 | Transformation | Staging and curated data, quality rules | D06, D07, D09 |
| 5 | Warehouse | Fact and dimension tables | D10 |
| 6 | Incremental loading | Monthly processing and reprocessing | D08 |
| 7 | Testing and optimisation | Test evidence, measurements, monitoring | D11, D12 |
| 8 | Handover | Documentation, reporting dataset, GitHub README, LinkedIn post | D13, D14 |

Logging and data quality checks are built as each pipeline is built, then tested together in week 7. To control cost, transformation and modelling are developed locally first, so Azure work in weeks 2 and 3 moves later, into one window of up to 30 days.

## 13. Final acceptance

- Original files are retained, with their metadata.
- Running the same month twice creates no duplicates.
- A corrected file replaces its month through the documented procedure.
- Rows and measure totals reconcile, and exceptions are traceable.
- Run times are measured and optimisation is supported by before-and-after evidence.
- Architecture, data dictionary, transformation rules and operating instructions are complete.

## 14. Decisions to confirm

| Decision | Recommendation |
| --- | --- |
| Months to load first | Three recent months, including September 2026 |
| Transformation engine | PySpark in Docker first; Databricks only if justified |
| Analytical store | Azure SQL Database |
| Azure subscription and spending limit | Azure free account, opened at the cloud stage; spending limit to be agreed |

## Appendix: interview preparation

| Term | Plain meaning | How to defend it |
| --- | --- | --- |
| Grain | What one fact row represents | It is fixed and tested before modelling, because a wrong grain gives wrong totals |
| Incremental loading | Processing only what is new or changed | It saves time and cost compared with reloading all history |
| Idempotency | Running again gives the same result | It makes retries safe |
| Medallion layers | Raw, cleaned and business-ready data | Each stage can be traced and rebuilt from the one before |
| Schema drift | The source layout changes over time | It is detected before bad data reaches the model |
| Reconciliation | Proving totals match the source | It is evidence that the pipeline can be trusted |
| Slowly changing dimension (type 2) | Keeping dated versions of a record | Past months keep the attributes that applied then |

**Likely question:** how do you handle a month that is republished?

**Your answer, once built:** I detect the change, keep both raw versions, validate the new file, replace only that month in one controlled operation and record the change in an audit table. September 2026 is a real example of why this matters.
