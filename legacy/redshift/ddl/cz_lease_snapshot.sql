-- Kestrel Leasing (fictional) - content zone output table
CREATE TABLE IF NOT EXISTS cz.lease_snapshot (
    snapshot_date      DATE         NOT NULL,
    contract_id        VARCHAR(10)  NOT NULL,
    customer_id        VARCHAR(10),
    customer_segment   VARCHAR(10),
    customer_state     CHAR(3),
    asset_class        VARCHAR(20),
    status_cd          CHAR(1),
    risk_grade         VARCHAR(8),
    principal_amt      NUMERIC(12,2),
    paid_to_date       NUMERIC(14,2),
    outstanding_amt    NUMERIC(14,2),
    paid_in_month      NUMERIC(14,2),
    extra_payment_cnt  INTEGER,
    payment_types      VARCHAR(100),
    months_elapsed     INTEGER,
    term_elapsed_pct   INTEGER,
    arrears_flag       CHAR(1)
)
DISTSTYLE KEY
DISTKEY (contract_id)
SORTKEY (snapshot_date, contract_id);
