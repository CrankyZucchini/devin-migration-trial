-- kestrel.gold.lease_snapshot: month-end snapshot of lease contracts for the risk feed.
-- Rebuild of legacy/redshift/cz_lease_snapshot.sql. Parameter: :month_end (YYYY-MM-DD,
-- last calendar day of the reported month). A re-run replaces only that snapshot_date.
-- Legacy behaviour is reproduced on purpose, including suspected bugs
-- (see docs/legacy_analysis.md). Redshift -> Spark notes are inline.

CREATE TABLE IF NOT EXISTS kestrel.gold.lease_snapshot (
    snapshot_date      DATE    NOT NULL,
    contract_id        STRING  NOT NULL,
    customer_id        STRING,
    customer_segment   STRING,
    customer_state     STRING,
    asset_class        STRING,
    status_cd          STRING,
    risk_grade         STRING,
    principal_amt      DECIMAL(12,2),
    paid_to_date       DECIMAL(14,2),
    outstanding_amt    DECIMAL(14,2),
    paid_in_month      DECIMAL(14,2),
    extra_payment_cnt  INT,
    payment_types      STRING,
    months_elapsed     INT,
    term_elapsed_pct   INT,
    arrears_flag       STRING
)
USING DELTA
PARTITIONED BY (snapshot_date);

INSERT INTO kestrel.gold.lease_snapshot
REPLACE WHERE snapshot_date = CAST(:month_end AS DATE)
WITH params AS (
    SELECT
        CAST(:month_end AS DATE) AS month_end,
        -- Redshift DATEADD(month, -1, d): same day of the previous month, clamped to its
        -- last day. Spark 3 add_months behaves the same (no snap to month end), so
        -- 2026-11-30 -> 2026-10-30 as in the legacy job.
        add_months(CAST(:month_end AS DATE), -1) AS prev_month_date
),

-- customer attributes as at month end (SCD2, eff_to exclusive)
cust AS (
    SELECT c.customer_id, c.segment, c.state
    FROM kestrel.silver.customers c
    CROSS JOIN params p
    WHERE c.eff_from <= p.month_end
      AND COALESCE(c.eff_to, DATE'9999-12-31') > p.month_end
),

-- latest risk grade effective on or before month end
grade AS (
    SELECT contract_id, grade
    FROM (
        SELECT r.contract_id, r.grade,
               ROW_NUMBER() OVER (PARTITION BY r.contract_id
                                  ORDER BY r.grade_eff_date DESC, r.grade_id DESC) AS rn
        FROM kestrel.silver.risk_grades r
        CROSS JOIN params p
        WHERE r.grade_eff_date <= p.month_end
    ) x
    WHERE rn = 1
),

pay AS (
    SELECT pm.contract_id,
           SUM(pm.amount) AS paid_to_date,
           SUM(CASE WHEN pm.payment_date > p.prev_month_date
                    THEN pm.amount ELSE 0 END) AS paid_in_month,
           COUNT(DISTINCT CASE WHEN pm.payment_type = 'EXTRA' THEN pm.payment_id END) AS extra_payment_cnt,
           -- LISTAGG(DISTINCT payment_type, '|') WITHIN GROUP (ORDER BY payment_type),
           -- which returns NULL when there is nothing to aggregate.
           CASE WHEN SIZE(COLLECT_SET(pm.payment_type)) > 0
                THEN ARRAY_JOIN(ARRAY_SORT(COLLECT_SET(pm.payment_type)), '|') END AS payment_types
    FROM kestrel.silver.payments pm
    CROSS JOIN params p
    WHERE pm.payment_date <= p.month_end
    GROUP BY pm.contract_id
),

base AS (
    SELECT k.*,
           p.month_end,
           -- status as at month end (silver.contracts only holds the current status)
           CASE WHEN k.closed_date IS NOT NULL AND k.closed_date <= p.month_end
                THEN k.status ELSE 'ACTIVE' END AS status_me,
           -- Redshift DATEDIFF(month, a, b) counts month boundaries crossed
           (YEAR(p.month_end) - YEAR(k.start_date)) * 12
               + (MONTH(p.month_end) - MONTH(k.start_date)) AS months_elapsed
    FROM kestrel.silver.contracts k
    CROSS JOIN params p
    WHERE k.start_date <= p.month_end
      AND (k.closed_date IS NULL OR k.closed_date > p.prev_month_date)
)

SELECT
    b.month_end                                                   AS snapshot_date,
    b.contract_id,
    b.customer_id,
    c.segment                                                     AS customer_segment,
    c.state                                                       AS customer_state,
    COALESCE(a.asset_class, 'OTHER')                              AS asset_class,
    CASE b.status_me
        WHEN 'ACTIVE'      THEN 'A'
        WHEN 'CLOSED'      THEN 'C'
        WHEN 'WRITTEN_OFF' THEN 'W'
        ELSE 'U'
    END                                                           AS status_cd,
    COALESCE(g.grade, 'UNRATED')                                  AS risk_grade,
    CAST(b.principal_amt AS DECIMAL(12,2))                        AS principal_amt,
    CAST(COALESCE(pm.paid_to_date, 0) AS DECIMAL(14,2))           AS paid_to_date,
    CAST(b.principal_amt - COALESCE(pm.paid_to_date, 0) AS DECIMAL(14,2)) AS outstanding_amt,
    CAST(COALESCE(pm.paid_in_month, 0) AS DECIMAL(14,2))          AS paid_in_month,
    CAST(COALESCE(pm.extra_payment_cnt, 0) AS INT)                AS extra_payment_cnt,
    pm.payment_types,
    CAST(b.months_elapsed AS INT)                                 AS months_elapsed,
    -- Redshift INTEGER * 100 / INTEGER is integer division (truncates); Spark needs DIV
    CAST(LEAST(b.months_elapsed * 100 DIV b.term_months, 100) AS INT) AS term_elapsed_pct,
    CASE WHEN b.status_me = 'ACTIVE' AND COALESCE(pm.paid_in_month, 0) < b.instalment_amt
         THEN 'Y' ELSE 'N' END                                    AS arrears_flag
FROM base b
JOIN cust c                          ON c.customer_id = b.customer_id
LEFT JOIN kestrel.silver.asset_types a ON a.asset_type_code = b.asset_type_code
LEFT JOIN grade g                    ON g.contract_id = b.contract_id
LEFT JOIN pay pm                     ON pm.contract_id = b.contract_id
