USE nhs_prescribing;
SELECT * FROM dw.load_audit ORDER BY load_id;

SELECT practice_code, postcode FROM dw.dim_practice WHERE practice_code = 'A82072';