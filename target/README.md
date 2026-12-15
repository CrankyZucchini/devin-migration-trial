# Target platform conventions (fictional)

Target: Databricks, Unity Catalog, Spark SQL. Medallion layers:

| Layer | Catalog.schema | Contents |
|---|---|---|
| Bronze | `kestrel.bronze` | Raw loads of the source extracts, all columns as string |
| Silver | `kestrel.silver` | Typed, cleaned tables, one per source table |
| Gold | `kestrel.gold` | Business-ready marts |

The snapshot becomes `kestrel.gold.lease_snapshot`, a Delta table partitioned by
`snapshot_date`. A re-run for a month end replaces only that month.

## Expected deliverables in this folder

```
target/
  silver/   one .sql per silver table
  gold/     lease_snapshot.sql (parameter: month_end)
  export/   export of one month end to the CSV contract in docs/output_spec.md
  tests/    reconciliation against data/expected/
```

## Conventions

- Spark SQL only for transformations; Python only for running locally and for tests
- No hard-coded dates in the gold logic; `month_end` is a parameter
- Column names snake_case, matching `docs/output_spec.md`
