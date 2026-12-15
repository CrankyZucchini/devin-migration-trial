-- Kestrel Leasing (fictional) - legacy Redshift staging tables
-- Loaded nightly from the core leasing system via COPY from S3 (CSV, empty field = NULL).

CREATE TABLE IF NOT EXISTS stg.customers (
    customer_id     VARCHAR(10)  NOT NULL ENCODE zstd,
    customer_name   VARCHAR(100)          ENCODE zstd,
    segment         VARCHAR(10)           ENCODE bytedict,
    state           CHAR(3)               ENCODE bytedict,
    eff_from        DATE         NOT NULL,
    eff_to          DATE,                 -- exclusive; NULL or 9999-12-31 = current
    is_current      CHAR(1)
)
DISTSTYLE KEY
DISTKEY (customer_id)
SORTKEY (customer_id, eff_from);

CREATE TABLE IF NOT EXISTS stg.contracts (
    contract_id     VARCHAR(10)  NOT NULL,
    customer_id     VARCHAR(10)  NOT NULL,
    asset_type_code CHAR(3),
    start_date      DATE         NOT NULL,
    end_date        DATE,
    principal_amt   NUMERIC(12,2),
    instalment_amt  NUMERIC(12,2),
    term_months     INTEGER,
    status          VARCHAR(12),          -- current status only (ACTIVE / CLOSED / WRITTEN_OFF)
    closed_date     DATE
)
DISTSTYLE KEY
DISTKEY (customer_id)
COMPOUND SORTKEY (contract_id, start_date);

CREATE TABLE IF NOT EXISTS stg.payments (
    payment_id      VARCHAR(10)  NOT NULL,
    contract_id     VARCHAR(10)  NOT NULL,
    payment_date    DATE,
    amount          NUMERIC(12,2),
    payment_type    VARCHAR(10)           -- SCHED / EXTRA / REVERSAL / MIGRATED
)
DISTSTYLE KEY
DISTKEY (contract_id)
SORTKEY (payment_date);

CREATE TABLE IF NOT EXISTS stg.risk_grades (
    grade_id        VARCHAR(10)  NOT NULL,
    contract_id     VARCHAR(10)  NOT NULL,
    grade           CHAR(1),
    grade_eff_date  DATE         NOT NULL
)
DISTSTYLE KEY
DISTKEY (contract_id)
SORTKEY (contract_id, grade_eff_date);

CREATE TABLE IF NOT EXISTS stg.asset_types (
    asset_type_code CHAR(3)      NOT NULL,
    asset_desc      VARCHAR(50),
    asset_class     VARCHAR(20)
)
DISTSTYLE ALL;
