# Output contract: lease_snapshot CSV (fictional)

One file per month end: `lease_snapshot_<YYYY-MM-DD>.csv`.

## Format

- UTF-8, comma separated, first line is the header
- Line ending `\n`
- One row per contract, sorted by `contract_id` ascending
- Dates `YYYY-MM-DD`
- Amounts with exactly 2 decimal places, no thousands separator
- NULL is written as an empty field
- No quoting unless a value contains a comma (none currently do)

## Columns (in this order)

| # | Column | Type | Description |
|---|---|---|---|
| 1 | snapshot_date | date | Month end being reported |
| 2 | contract_id | string | Lease contract |
| 3 | customer_id | string | Customer |
| 4 | customer_segment | string | Customer segment as at month end |
| 5 | customer_state | string | Customer state as at month end |
| 6 | asset_class | string | Class of the leased asset |
| 7 | status_cd | string(1) | Contract status as at month end |
| 8 | risk_grade | string | Risk grade as at month end |
| 9 | principal_amt | decimal(12,2) | Amount financed |
| 10 | paid_to_date | decimal(14,2) | Total paid up to month end |
| 11 | outstanding_amt | decimal(14,2) | Principal less paid to date |
| 12 | paid_in_month | decimal(14,2) | Paid during the reporting month |
| 13 | extra_payment_cnt | integer | Number of extra payments to date |
| 14 | payment_types | string | Distinct payment types seen to date |
| 15 | months_elapsed | integer | Months since contract start |
| 16 | term_elapsed_pct | integer | Share of term elapsed, capped at 100 |
| 17 | arrears_flag | string(1) | Y if the contract is in arrears |

The legacy SQL is the authoritative definition of each column.
