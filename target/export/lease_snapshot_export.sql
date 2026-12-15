-- Export of one month end of kestrel.gold.lease_snapshot to the CSV contract in
-- docs/output_spec.md. Parameter: :month_end. Every column is rendered as the exact
-- text written to the file; NULL stays NULL and is written as an empty field.
SELECT
    DATE_FORMAT(snapshot_date, 'yyyy-MM-dd')   AS snapshot_date,
    contract_id,
    customer_id,
    customer_segment,
    customer_state,
    asset_class,
    status_cd,
    risk_grade,
    CAST(principal_amt     AS STRING)          AS principal_amt,
    CAST(paid_to_date      AS STRING)          AS paid_to_date,
    CAST(outstanding_amt   AS STRING)          AS outstanding_amt,
    CAST(paid_in_month     AS STRING)          AS paid_in_month,
    CAST(extra_payment_cnt AS STRING)          AS extra_payment_cnt,
    payment_types,
    CAST(months_elapsed    AS STRING)          AS months_elapsed,
    CAST(term_elapsed_pct  AS STRING)          AS term_elapsed_pct,
    arrears_flag
FROM kestrel.gold.lease_snapshot
WHERE snapshot_date = CAST(:month_end AS DATE)
ORDER BY contract_id
