IF DB_ID('nhs_prescribing') IS NULL CREATE DATABASE nhs_prescribing;
GO
ALTER DATABASE nhs_prescribing SET RECOVERY SIMPLE;
GO
USE nhs_prescribing;
GO
IF SCHEMA_ID('dw') IS NULL EXEC('CREATE SCHEMA dw');
GO
IF OBJECT_ID('dw.dim_date') IS NULL
CREATE TABLE dw.dim_date (
    date_key INT NOT NULL PRIMARY KEY, year_month CHAR(7), [year] INT,
    month_number INT, financial_year CHAR(7));

IF OBJECT_ID('dw.dim_practice') IS NULL
CREATE TABLE dw.dim_practice (
    practice_key BIGINT NOT NULL PRIMARY KEY, practice_code NVARCHAR(20),
    practice_name NVARCHAR(200), address_1 NVARCHAR(200), address_2 NVARCHAR(200),
    address_3 NVARCHAR(200), address_4 NVARCHAR(200), postcode NVARCHAR(20));

IF OBJECT_ID('dw.dim_organisation') IS NULL
CREATE TABLE dw.dim_organisation (
    organisation_key BIGINT NOT NULL PRIMARY KEY, pco_code NVARCHAR(20),
    icb_code NVARCHAR(20), pco_name NVARCHAR(200), icb_name NVARCHAR(200));

IF OBJECT_ID('dw.dim_geography') IS NULL
CREATE TABLE dw.dim_geography (
    geography_key BIGINT NOT NULL PRIMARY KEY, regional_office_code NVARCHAR(20),
    regional_office_name NVARCHAR(200));

IF OBJECT_ID('dw.dim_medicine') IS NULL
CREATE TABLE dw.dim_medicine (
    medicine_key BIGINT NOT NULL PRIMARY KEY, bnf_presentation_code NVARCHAR(30),
    snomed_code NVARCHAR(30), bnf_presentation_name NVARCHAR(300),
    bnf_chemical_substance_code NVARCHAR(30), bnf_chemical_substance NVARCHAR(300),
    bnf_chapter_plus_code NVARCHAR(200));
GO
IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = 'pf_month')
BEGIN
    CREATE PARTITION FUNCTION pf_month (INT) AS RANGE RIGHT FOR VALUES (
        202601,202602,202603,202604,202605,202606,202607,202608,202609,202610,202611,202612,
        202701,202702,202703,202704,202705,202706,202707,202708,202709,202710,202711,202712);
    CREATE PARTITION SCHEME ps_month AS PARTITION pf_month ALL TO ([PRIMARY]);
END
GO
-- Two identical tables: data is loaded into fact_load, then switched into fact_prescribing
DECLARE @name SYSNAME, @sql NVARCHAR(MAX);
DECLARE tables CURSOR LOCAL FOR SELECT v FROM (VALUES ('fact_prescribing'), ('fact_load')) t(v);
OPEN tables;
FETCH NEXT FROM tables INTO @name;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF OBJECT_ID('dw.' + @name) IS NULL
    BEGIN
        SET @sql = N'CREATE TABLE dw.' + @name + N' (
            date_key INT NOT NULL, practice_key BIGINT NOT NULL,
            organisation_key BIGINT NOT NULL, geography_key BIGINT NOT NULL,
            medicine_key BIGINT NOT NULL, quantity DECIMAL(20,6) NOT NULL,
            items BIGINT, total_quantity DECIMAL(20,6), adq_usage DECIMAL(20,6),
            nic DECIMAL(20,6), actual_cost DECIMAL(20,6), source_rows BIGINT
        ) ON ps_month(date_key);
        CREATE CLUSTERED COLUMNSTORE INDEX cci_' + @name + N' ON dw.' + @name +
            N' ON ps_month(date_key);';
        EXEC (@sql);
    END
    FETCH NEXT FROM tables INTO @name;
END