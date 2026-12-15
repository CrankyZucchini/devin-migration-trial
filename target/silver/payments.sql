-- kestrel.silver.payments: typed copy of kestrel.bronze.payments.
-- Faithful to the source: duplicate rows and rows with a NULL payment_date are kept,
-- because the legacy snapshot depends on them (see docs/legacy_analysis.md).
CREATE OR REPLACE TABLE kestrel.silver.payments
USING DELTA
AS
SELECT
    CAST(NULLIF(payment_id, '')   AS STRING)        AS payment_id,
    CAST(NULLIF(contract_id, '')  AS STRING)        AS contract_id,
    CAST(NULLIF(payment_date, '') AS DATE)          AS payment_date,
    CAST(NULLIF(amount, '')       AS DECIMAL(12,2)) AS amount,
    CAST(NULLIF(payment_type, '') AS STRING)        AS payment_type
FROM kestrel.bronze.payments
