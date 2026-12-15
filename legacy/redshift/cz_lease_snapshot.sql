-- Kestrel Leasing (fictional) - monthly lease snapshot for the risk feed
-- Runs once a month after month end. The scheduler replaces {{month_end}} with the
-- last calendar day of the month being reported (YYYY-MM-DD).
-- Re-runs delete the snapshot first.

DELETE FROM cz.lease_snapshot WHERE snapshot_date = '{{month_end}}'::DATE;

INSERT INTO cz.lease_snapshot
WITH params AS (
    SELECT '{{month_end}}'::DATE AS month_end
),

-- customer attributes as at month end (SCD2, eff_to exclusive)
cust AS (
    SELECT c.customer_id, c.segment, c.state
    FROM stg.customers c, params p
    WHERE c.eff_from <= p.month_end
      AND NVL(c.eff_to, '9999-12-31'::DATE) > p.month_end
),

-- latest risk grade effective on or before month end
grade AS (
    SELECT contract_id, grade
    FROM (
        SELECT r.contract_id, r.grade,
               ROW_NUMBER() OVER (PARTITION BY r.contract_id ORDER BY r.grade_eff_date DESC) AS rn
        FROM stg.risk_grades r, params p
        WHERE r.grade_eff_date <= p.month_end
    ) x
    WHERE rn = 1
),

pay AS (
    SELECT pm.contract_id,
           SUM(pm.amount) AS paid_to_date,
           SUM(CASE WHEN pm.payment_date > DATEADD(month, -1, p.month_end)
                    THEN pm.amount ELSE 0 END) AS paid_in_month,
           COUNT(DISTINCT CASE WHEN pm.payment_type = 'EXTRA' THEN pm.payment_id END) AS extra_payment_cnt,
           LISTAGG(DISTINCT pm.payment_type, '|') WITHIN GROUP (ORDER BY pm.payment_type) AS payment_types
    FROM stg.payments pm, params p
    WHERE pm.payment_date <= p.month_end
    GROUP BY pm.contract_id
),

base AS (
    SELECT k.*,
           p.month_end,
           -- status as at month end (stg.contracts only holds the current status)
           CASE WHEN k.closed_date IS NOT NULL AND k.closed_date <= p.month_end
                THEN k.status ELSE 'ACTIVE' END AS status_me
    FROM stg.contracts k, params p
    WHERE k.start_date <= p.month_end
      AND (k.closed_date IS NULL OR k.closed_date > DATEADD(month, -1, p.month_end))
)

SELECT
    b.month_end                                           AS snapshot_date,
    b.contract_id,
    b.customer_id,
    c.segment                                             AS customer_segment,
    c.state                                               AS customer_state,
    NVL(a.asset_class, 'OTHER')                           AS asset_class,
    DECODE(b.status_me, 'ACTIVE', 'A', 'CLOSED', 'C', 'WRITTEN_OFF', 'W', 'U') AS status_cd,
    NVL(g.grade, 'UNRATED')                               AS risk_grade,
    b.principal_amt,
    NVL(pm.paid_to_date, 0)                               AS paid_to_date,
    b.principal_amt - NVL(pm.paid_to_date, 0)             AS outstanding_amt,
    NVL(pm.paid_in_month, 0)                              AS paid_in_month,
    NVL(pm.extra_payment_cnt, 0)                          AS extra_payment_cnt,
    pm.payment_types,
    DATEDIFF(month, b.start_date, b.month_end)            AS months_elapsed,
    LEAST(DATEDIFF(month, b.start_date, b.month_end) * 100 / b.term_months, 100) AS term_elapsed_pct,
    CASE WHEN b.status_me = 'ACTIVE' AND NVL(pm.paid_in_month, 0) < b.instalment_amt
         THEN 'Y' ELSE 'N' END                            AS arrears_flag
FROM base b
JOIN cust c             ON c.customer_id = b.customer_id
LEFT JOIN stg.asset_types a ON a.asset_type_code = b.asset_type_code
LEFT JOIN grade g       ON g.contract_id = b.contract_id
LEFT JOIN pay pm        ON pm.contract_id = b.contract_id;
