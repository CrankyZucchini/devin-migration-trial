-- kestrel.silver.asset_types: typed copy of kestrel.bronze.asset_types.
-- Faithful to the source: no deduplication, no filtering. Empty string = NULL (as Redshift COPY).
CREATE OR REPLACE TABLE kestrel.silver.asset_types
USING DELTA
AS
SELECT
    CAST(NULLIF(asset_type_code, '') AS STRING) AS asset_type_code,
    CAST(NULLIF(asset_desc, '')      AS STRING) AS asset_desc,
    CAST(NULLIF(asset_class, '')     AS STRING) AS asset_class
FROM kestrel.bronze.asset_types
