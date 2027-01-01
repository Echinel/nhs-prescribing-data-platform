USE nhs_prescribing;
SET QUOTED_IDENTIFIER ON;
GO
-- last_date_key records the newest month that described each row
IF COL_LENGTH('dw.dim_practice', 'last_date_key') IS NULL ALTER TABLE dw.dim_practice ADD last_date_key INT;
IF COL_LENGTH('dw.dim_organisation', 'last_date_key') IS NULL ALTER TABLE dw.dim_organisation ADD last_date_key INT;
IF COL_LENGTH('dw.dim_geography', 'last_date_key') IS NULL ALTER TABLE dw.dim_geography ADD last_date_key INT;
IF COL_LENGTH('dw.dim_medicine', 'last_date_key') IS NULL ALTER TABLE dw.dim_medicine ADD last_date_key INT;

-- One copy of each practice's details per month: the source of its history
IF OBJECT_ID('dw.practice_month') IS NULL
CREATE TABLE dw.practice_month (
    date_key INT NOT NULL, practice_key BIGINT NOT NULL, practice_code NVARCHAR(20),
    practice_name NVARCHAR(200), address_1 NVARCHAR(200), address_2 NVARCHAR(200),
    address_3 NVARCHAR(200), address_4 NVARCHAR(200), postcode NVARCHAR(20),
    PRIMARY KEY (practice_key, date_key));
GO
SET XACT_ABORT ON;
DECLARE @month INT = $(month_key);

BEGIN TRANSACTION;

INSERT INTO dw.dim_date (date_key, year_month, [year], month_number, financial_year)
SELECT s.date_key, s.year_month, s.[year], s.month_number, s.financial_year
FROM dw.stg_dim_date s
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_date t WHERE t.date_key = s.date_key);

-- practice: update only if this month is not older than the one already held, then add new rows
UPDATE t SET t.practice_code = s.practice_code, t.practice_name = s.practice_name, t.address_1 = s.address_1, t.address_2 = s.address_2, t.address_3 = s.address_3, t.address_4 = s.address_4, t.postcode = s.postcode, t.last_date_key = @month
FROM dw.dim_practice t JOIN dw.stg_dim_practice s ON s.practice_key = t.practice_key
WHERE ISNULL(t.last_date_key, 0) <= @month;

INSERT INTO dw.dim_practice (practice_key, practice_code, practice_name, address_1, address_2, address_3, address_4, postcode, last_date_key)
SELECT s.practice_key, s.practice_code, s.practice_name, s.address_1, s.address_2, s.address_3, s.address_4, s.postcode, @month
FROM dw.stg_dim_practice s
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_practice t WHERE t.practice_key = s.practice_key);

-- organisation: update only if this month is not older than the one already held, then add new rows
UPDATE t SET t.pco_code = s.pco_code, t.icb_code = s.icb_code, t.pco_name = s.pco_name, t.icb_name = s.icb_name, t.last_date_key = @month
FROM dw.dim_organisation t JOIN dw.stg_dim_organisation s ON s.organisation_key = t.organisation_key
WHERE ISNULL(t.last_date_key, 0) <= @month;

INSERT INTO dw.dim_organisation (organisation_key, pco_code, icb_code, pco_name, icb_name, last_date_key)
SELECT s.organisation_key, s.pco_code, s.icb_code, s.pco_name, s.icb_name, @month
FROM dw.stg_dim_organisation s
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_organisation t WHERE t.organisation_key = s.organisation_key);

-- geography: update only if this month is not older than the one already held, then add new rows
UPDATE t SET t.regional_office_code = s.regional_office_code, t.regional_office_name = s.regional_office_name, t.last_date_key = @month
FROM dw.dim_geography t JOIN dw.stg_dim_geography s ON s.geography_key = t.geography_key
WHERE ISNULL(t.last_date_key, 0) <= @month;

INSERT INTO dw.dim_geography (geography_key, regional_office_code, regional_office_name, last_date_key)
SELECT s.geography_key, s.regional_office_code, s.regional_office_name, @month
FROM dw.stg_dim_geography s
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_geography t WHERE t.geography_key = s.geography_key);

-- medicine: update only if this month is not older than the one already held, then add new rows
UPDATE t SET t.bnf_presentation_code = s.bnf_presentation_code, t.snomed_code = s.snomed_code, t.bnf_presentation_name = s.bnf_presentation_name, t.bnf_chemical_substance_code = s.bnf_chemical_substance_code, t.bnf_chemical_substance = s.bnf_chemical_substance, t.bnf_chapter_plus_code = s.bnf_chapter_plus_code, t.last_date_key = @month
FROM dw.dim_medicine t JOIN dw.stg_dim_medicine s ON s.medicine_key = t.medicine_key
WHERE ISNULL(t.last_date_key, 0) <= @month;

INSERT INTO dw.dim_medicine (medicine_key, bnf_presentation_code, snomed_code, bnf_presentation_name, bnf_chemical_substance_code, bnf_chemical_substance, bnf_chapter_plus_code, last_date_key)
SELECT s.medicine_key, s.bnf_presentation_code, s.snomed_code, s.bnf_presentation_name, s.bnf_chemical_substance_code, s.bnf_chemical_substance, s.bnf_chapter_plus_code, @month
FROM dw.stg_dim_medicine s
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_medicine t WHERE t.medicine_key = s.medicine_key);

DELETE FROM dw.practice_month WHERE date_key = @month;   -- makes reruns safe
INSERT INTO dw.practice_month (date_key, practice_key, practice_code, practice_name, address_1, address_2, address_3, address_4, postcode)
SELECT @month, practice_key, practice_code, practice_name, address_1, address_2, address_3, address_4, postcode FROM dw.stg_dim_practice;

-- Keep the last known address when the latest month has none (history is left as published)
UPDATE d SET d.address_1 = p.address_1, d.address_2 = p.address_2, d.address_3 = p.address_3,
             d.address_4 = p.address_4, d.postcode = p.postcode
FROM dw.dim_practice d
CROSS APPLY (SELECT TOP 1 * FROM dw.practice_month m
             WHERE m.practice_key = d.practice_key AND m.postcode IS NOT NULL
             ORDER BY m.date_key DESC) p
WHERE d.postcode IS NULL;

COMMIT;
GO
-- Type 2 history: a new version starts whenever a practice's details change
CREATE OR ALTER VIEW dw.vw_practice_history AS
WITH marked AS (
    SELECT *, CONCAT(practice_code, '|', practice_name, '|', address_1, '|', address_2, '|', address_3, '|', address_4, '|', postcode) AS details
    FROM dw.practice_month
), flagged AS (
    SELECT *, CASE WHEN details = LAG(details) OVER (PARTITION BY practice_key ORDER BY date_key)
                   THEN 0 ELSE 1 END AS is_change
    FROM marked
), numbered AS (
    SELECT *, SUM(is_change) OVER (PARTITION BY practice_key ORDER BY date_key
                                   ROWS UNBOUNDED PRECEDING) AS version_number
    FROM flagged
)
SELECT practice_key, practice_code, practice_name, address_1, address_2, address_3, address_4, postcode, version_number,
       MIN(date_key) AS valid_from, MAX(date_key) AS valid_to
FROM numbered
GROUP BY practice_key, practice_code, practice_name, address_1, address_2, address_3, address_4, postcode, version_number;
GO