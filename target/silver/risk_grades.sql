-- kestrel.silver.risk_grades: typed copy of kestrel.bronze.risk_grades.
-- Faithful to the source: no deduplication, no filtering. Empty string = NULL (as Redshift COPY).
CREATE OR REPLACE TABLE kestrel.silver.risk_grades
USING DELTA
AS
SELECT
    CAST(NULLIF(grade_id, '')       AS STRING) AS grade_id,
    CAST(NULLIF(contract_id, '')    AS STRING) AS contract_id,
    CAST(NULLIF(grade, '')          AS STRING) AS grade,
    CAST(NULLIF(grade_eff_date, '') AS DATE)   AS grade_eff_date
FROM kestrel.bronze.risk_grades
