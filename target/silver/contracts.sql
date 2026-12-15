-- kestrel.silver.contracts: typed copy of kestrel.bronze.contracts (current status only).
-- Faithful to the source: no deduplication, no filtering. Empty string = NULL (as Redshift COPY).
CREATE OR REPLACE TABLE kestrel.silver.contracts
USING DELTA
AS
SELECT
    CAST(NULLIF(contract_id, '')     AS STRING)        AS contract_id,
    CAST(NULLIF(customer_id, '')     AS STRING)        AS customer_id,
    CAST(NULLIF(asset_type_code, '') AS STRING)        AS asset_type_code,
    CAST(NULLIF(start_date, '')      AS DATE)          AS start_date,
    CAST(NULLIF(end_date, '')        AS DATE)          AS end_date,
    CAST(NULLIF(principal_amt, '')   AS DECIMAL(12,2)) AS principal_amt,
    CAST(NULLIF(instalment_amt, '')  AS DECIMAL(12,2)) AS instalment_amt,
    CAST(NULLIF(term_months, '')     AS INT)           AS term_months,
    CAST(NULLIF(status, '')          AS STRING)        AS status,
    CAST(NULLIF(closed_date, '')     AS DATE)          AS closed_date
FROM kestrel.bronze.contracts
