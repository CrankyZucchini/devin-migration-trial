# Legacy analysis and Databricks rebuild: cz.lease_snapshot (fictional)

## 1. Lineage

```
core leasing system --COPY (CSV, empty = NULL)--> stg.customers / stg.contracts / stg.payments
                                                  stg.risk_grades / stg.asset_types
  --> legacy/redshift/cz_lease_snapshot.sql (DELETE + INSERT for {{month_end}})
  --> cz.lease_snapshot
  --> legacy/redshift/unload_lease_snapshot.sql (UNLOAD CSV HEADER PARALLEL OFF, ORDER BY contract_id)
  --> s3://kestrel-legacy-exports/risk_feed/lease_snapshot_{{month_end}}_...
```

Scheduler: 06:00 on the 2nd of each month, `month_end` = last day of the previous month;
export depends on build.

Databricks rebuild:

```
data/source/*.csv --> kestrel.bronze.* (all strings)
  --> target/silver/*.sql          kestrel.silver.* (typed, faithful copy: no dedup, no filters)
  --> target/gold/lease_snapshot.sql   kestrel.gold.lease_snapshot (Delta, PARTITIONED BY snapshot_date,
                                       INSERT ... REPLACE WHERE snapshot_date = :month_end)
  --> target/export/lease_snapshot_export.sql + write_csv.py   lease_snapshot_<month_end>.csv
```

## 2. Row set (which contracts get a row)

From `stg.contracts` (`base`):

- `start_date <= month_end`, and
- `closed_date IS NULL OR closed_date > DATEADD(month, -1, month_end)`
  (intended as "open, or closed during the reported month"), and
- an INNER JOIN to the customer version valid at month end must succeed.

## 3. Joins

| Join | Type | Rule | Fallback |
|---|---|---|---|
| `cust` (stg.customers, SCD2) | INNER | `eff_from <= month_end AND NVL(eff_to, 9999-12-31) > month_end` (eff_to exclusive) | contract is **dropped** |
| stg.asset_types | LEFT | `asset_type_code` | `asset_class = 'OTHER'` |
| `grade` (stg.risk_grades) | LEFT | latest `grade_eff_date <= month_end` (`ROW_NUMBER ... DESC`) | `'UNRATED'` |
| `pay` (stg.payments) | LEFT | aggregate of payments with `payment_date <= month_end` | 0 / NULL |

## 4. Column rules and time rules

| Column | Legacy rule |
|---|---|
| snapshot_date | `month_end` |
| customer_segment / customer_state | SCD2 version valid at month end |
| status_cd | `status_me` = current `status` if `closed_date <= month_end`, else `'ACTIVE'`; DECODE to A / C / W, anything else `U` |
| risk_grade | latest grade effective on or before month end, else `UNRATED` |
| paid_to_date | `SUM(amount)` of payments dated `<= month_end` (row level, duplicates included) |
| outstanding_amt | `principal_amt - paid_to_date` (not floored at 0) |
| paid_in_month | `SUM(amount)` where `payment_date > DATEADD(month, -1, month_end)` |
| extra_payment_cnt | `COUNT(DISTINCT payment_id)` of `EXTRA` payments to date |
| payment_types | `LISTAGG(DISTINCT payment_type, '\|')` sorted; NULL if no payments |
| months_elapsed | `DATEDIFF(month, start_date, month_end)` = month boundaries crossed, not whole months |
| term_elapsed_pct | `LEAST(months_elapsed * 100 / term_months, 100)`, **integer division** (truncates) |
| arrears_flag | `Y` if `status_me = 'ACTIVE'` and `paid_in_month < instalment_amt`, else `N` |

`DATEADD(month, -1, d)` keeps the day of month, clamped to the length of the previous month:
2026-10-31 -> 2026-09-30, but 2026-11-30 -> **2026-10-30**.

## 5. Redshift -> Spark SQL translation

| Redshift | Spark SQL used | Note |
|---|---|---|
| `DATEADD(month, -1, d)` | `add_months(d, -1)` | Spark 3 does not snap to month end, so it matches Redshift (tested) |
| `DATEDIFF(month, a, b)` | `(YEAR(b)-YEAR(a))*12 + (MONTH(b)-MONTH(a))` | Spark `months_between` is fractional |
| `INT * 100 / INT` | `INT * 100 DIV INT` | Spark `/` returns a double |
| `LISTAGG(DISTINCT x, '\|') WITHIN GROUP (ORDER BY x)` | `ARRAY_JOIN(ARRAY_SORT(COLLECT_SET(x)), '\|')`, NULL when empty | |
| `NVL`, `DECODE` | `COALESCE`, `CASE` | |
| `DELETE` + `INSERT` | `INSERT INTO ... REPLACE WHERE snapshot_date = :month_end` | only that partition is replaced (tested) |
| `ROW_NUMBER() ... ORDER BY grade_eff_date DESC` | same, plus `grade_id DESC` tie-break | legacy order is arbitrary on ties; no ties in the data |
| CHAR(1)/CHAR(3) columns | STRING | the legacy CSV has no trailing pad (e.g. `SA`), so STRING reproduces it |
| UNLOAD CSV HEADER, PARALLEL OFF, ORDER BY | export query + `write_csv.py` (one file, `\n`, minimal quoting) | |

## 6. Edge cases exercised by the data

| Case | Contract | Effect in the legacy output |
|---|---|---|
| Customer record starts after contract start | K1009 / C008 (`eff_from` 2026-11-15) | missing from 2026-10-31 snapshot |
| Customer SCD change on month end, eff_to exclusive | C004 (TAS from 2026-10-31) | K1005 shows TAS on 2026-10-31 |
| Customer SCD change mid-month | C002 (MIDMKT from 2026-11-10) | K1002/K1003 CORP in Oct, MIDMKT in Nov |
| Closed after month end | K1005 (closed 2026-11-05) | `A` in Oct, `C` in Nov, arrears not assessed in Nov |
| Written off on month end | K1011 (2026-10-31) | `W` in Oct **and** Nov |
| Closed long ago | K1008 | never reported |
| Starts after month end | K1010 (2026-12-01) | never reported |
| Starts on month end | K1012 (2026-11-30) | months 0, arrears `Y` |
| Unknown asset type | K1009 (`MAR`) | `OTHER` |
| Grade effective after month end | K1003 (2026-12-01) | `UNRATED` |
| Grade effective on month end | K1004 `D` (2026-10-31) | `D` on 2026-10-31 |
| Duplicate payment row | P0003 (K1001) | 700 counted twice |
| Payment with NULL date | P0027 (K1007) | ignored |
| Payment on last day of previous month | P0007 (K1002, 2026-10-31) | counted in Oct and Nov `paid_in_month` |
| Reversal in month | P0022 (K1006) | Nov `paid_in_month` = 0, arrears `Y` |
| EXTRA payment | P0014 (K1004), P0018 (K1005) | `extra_payment_cnt` 1, arrears covered by extra |
| Contract with no payments | K1003 Oct, K1012 Nov | 0.00 amounts, empty `payment_types` |

## 7. Reconciliation

`target/tests/test_reconciliation.py` builds both month ends from `data/source/` with local
PySpark + Delta and compares the exported files with `data/expected/` byte for byte (with a
cell-level diff on failure).

| Month end | Expected rows | Rebuilt rows | Result |
|---|---|---|---|
| 2026-10-31 | 9 | 9 | byte-identical, 0 differences |
| 2026-11-30 | 11 | 11 | byte-identical, 0 differences |

The tests also check that re-running one month leaves the other month untouched, that the gold
table is a Delta table partitioned by `snapshot_date`, that `add_months` matches `DATEADD`
clamping, and that the gold SQL has no hard-coded dates.

Run locally (Java 17, Python 3.10):

```
pip install -r target/requirements.txt
python -m pytest target/tests                     # reconciliation
python target/run_local.py --month-end 2026-10-31 --month-end 2026-11-30 --out out/
```

Local Spark has no Unity Catalog, so `run_local.py` drops the `kestrel.` catalog prefix.

## 8. Suspected bugs in the legacy logic (reproduced, for the business to decide)

1. **`paid_in_month` window overlaps the previous month.** `payment_date > DATEADD(month, -1, month_end)`
   starts at the same day of the previous month, not its last day. When the previous month is longer
   (month ends Feb, Apr, Jun, Sep, Nov) its last day(s) are counted again. K1002: P0007 (2026-10-31,
   3300) is in Oct **and** Nov, so Nov `paid_in_month` = 6600.
2. **Contracts closed at the end of the previous month reappear.** Same window in the `base` filter.
   K1011 (written off 2026-10-31) is reported again on 2026-11-30.
3. **INNER JOIN to customers drops contracts.** If no customer version is valid at month end the
   contract silently disappears. K1009 is missing from 2026-10-31 although it started 2026-10-01 and had
   a payment (P0030) that month. Overlapping SCD2 versions would duplicate rows instead.
4. **Duplicate payment rows are double counted.** P0003 is loaded twice; K1001 `paid_to_date` is 700
   too high in both months and Oct `paid_in_month` is 1400. `extra_payment_cnt` uses
   `COUNT(DISTINCT payment_id)`, so the two measures treat duplicates inconsistently.
5. **Payments with a NULL `payment_date` are silently dropped.** P0027 (K1007, 1750) never counts,
   so K1007 `paid_to_date` and `outstanding_amt` are off by 1750.
6. **New contracts are flagged in arrears before the first instalment is due.** K1003 (started
   2026-10-20) is `Y` in Oct; K1012 (started 2026-11-30) is `Y` in Nov.
7. **Arrears uses only the in-month cash, net of reversals.** K1006's Nov reversal of an earlier
   payment (P0022) cancels the Nov instalment, so it is `Y` although the account is not behind in total;
   conversely, cumulative shortfalls are not detected.
8. **Status before closure is assumed to be ACTIVE.** `stg.contracts` holds only the current status, so
   a contract that is `CLOSED`/`WRITTEN_OFF` with a NULL `closed_date` shows as `A` forever, and a
   past status change other than closure cannot be reported. (Not present in the data.)
9. **Non-deterministic risk grade on ties.** Two grades with the same `grade_eff_date` give an arbitrary
   result. The rebuild adds `grade_id DESC` as a tie-break. (Not present in the data.)
10. **`term_months` of 0 fails the job; NULL gives 100.** Division by zero errors in Redshift;
    `LEAST` ignores the NULL so a missing term shows 100% elapsed. (Not present in the data.)
11. **`months_elapsed` counts month boundaries, not whole months**, and `term_elapsed_pct` truncates.
    K1003 (started 2026-10-20) shows 1 month on 2026-11-30; K1005 shows 97 for 97.2%. Probably
    intended, listed for confirmation.
12. **`outstanding_amt` is not floored at 0**, so overpayments would export negative balances.
    (Not present in the data.)
