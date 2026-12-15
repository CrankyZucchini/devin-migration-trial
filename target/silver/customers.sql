-- kestrel.silver.customers: typed copy of kestrel.bronze.customers (SCD2, eff_to exclusive).
-- Faithful to the source: no deduplication, no filtering. Empty string = NULL (as Redshift COPY).
CREATE OR REPLACE TABLE kestrel.silver.customers
USING DELTA
AS
SELECT
    CAST(NULLIF(customer_id, '')   AS STRING) AS customer_id,
    CAST(NULLIF(customer_name, '') AS STRING) AS customer_name,
    CAST(NULLIF(segment, '')       AS STRING) AS segment,
    CAST(NULLIF(state, '')         AS STRING) AS state,
    CAST(NULLIF(eff_from, '')      AS DATE)   AS eff_from,
    CAST(NULLIF(eff_to, '')        AS DATE)   AS eff_to,
    CAST(NULLIF(is_current, '')    AS STRING) AS is_current
FROM kestrel.bronze.customers
