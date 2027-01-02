USE nhs_prescribing;
GO
IF SCHEMA_ID('rpt') IS NULL EXEC('CREATE SCHEMA rpt');
GO
-- Summary by month, region, organisation and BNF chapter / chemical substance
CREATE OR ALTER VIEW rpt.vw_prescribing_summary AS
SELECT f.date_key, f.geography_key, f.organisation_key,
       m.bnf_chapter_plus_code AS bnf_chapter,
       m.bnf_chemical_substance AS chemical_substance,
       SUM(f.items) AS items, SUM(f.nic) AS nic, SUM(f.actual_cost) AS actual_cost
FROM dw.fact_prescribing f
JOIN dw.dim_medicine m ON m.medicine_key = f.medicine_key
GROUP BY f.date_key, f.geography_key, f.organisation_key,
         m.bnf_chapter_plus_code, m.bnf_chemical_substance;
GO
-- Summary by month, practice and BNF chapter
CREATE OR ALTER VIEW rpt.vw_practice_summary AS
SELECT f.date_key, f.practice_key, m.bnf_chapter_plus_code AS bnf_chapter,
       SUM(f.items) AS items, SUM(f.nic) AS nic, SUM(f.actual_cost) AS actual_cost
FROM dw.fact_prescribing f
JOIN dw.dim_medicine m ON m.medicine_key = f.medicine_key
GROUP BY f.date_key, f.practice_key, m.bnf_chapter_plus_code;
GO
-- One row per chapter, so one slicer can filter both summaries
CREATE OR ALTER VIEW rpt.vw_chapter AS
SELECT DISTINCT bnf_chapter_plus_code AS bnf_chapter FROM dw.dim_medicine;
GO