USE nhs_prescribing;
GO
IF OBJECT_ID('dw.load_audit') IS NULL
CREATE TABLE dw.load_audit (
    load_id INT IDENTITY(1,1) PRIMARY KEY,
    date_key INT NOT NULL,
    file_name NVARCHAR(200) NOT NULL,
    sha256 CHAR(64) NOT NULL,
    file_bytes BIGINT NOT NULL,
    status VARCHAR(10) NOT NULL,          -- STARTED, SUCCESS or FAILED
    failed_step VARCHAR(30) NULL,
    source_rows BIGINT NULL,
    fact_rows BIGINT NULL,
    started_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    finished_at DATETIME2(0) NULL
);