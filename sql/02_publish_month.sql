USE nhs_prescribing;
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @month INT = $(month_key);
DECLARE @partition INT = $PARTITION.pf_month(@month);

-- Refuse to publish an empty or mixed load
IF NOT EXISTS (SELECT 1 FROM dw.fact_load WHERE date_key = @month)
    THROW 50001, 'fact_load has no rows for this month.', 1;
IF EXISTS (SELECT 1 FROM dw.fact_load WHERE date_key <> @month)
    THROW 50002, 'fact_load contains another month.', 1;

-- Replace the month in one transaction
BEGIN TRANSACTION;
    TRUNCATE TABLE dw.fact_prescribing WITH (PARTITIONS (@partition));
    ALTER TABLE dw.fact_load SWITCH PARTITION @partition
        TO dw.fact_prescribing PARTITION @partition;
COMMIT;

-- Reconciliation and storage size
SELECT COUNT_BIG(*) AS fact_rows, SUM(source_rows) AS source_rows, SUM(items) AS items,
       SUM(nic) AS nic, SUM(actual_cost) AS actual_cost
FROM dw.fact_prescribing WHERE date_key = @month;

EXEC sp_spaceused 'dw.fact_prescribing';