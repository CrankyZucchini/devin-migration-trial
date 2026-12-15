# devin-migration-trial

A small, **fully fictional** legacy content zone used to trial AI-assisted migrations.
Kestrel Leasing is a made-up company. No real company, system, schema or data is used.

## Scenario

Kestrel Leasing runs a monthly job on a legacy Amazon Redshift warehouse. The job builds
`cz.lease_snapshot`, a month-end snapshot of lease contracts, and exports it as one CSV
for a downstream risk system.

The warehouse is being retired. The snapshot must be rebuilt on Databricks as a gold-layer
table, and the exported CSV must stay **identical** to what the legacy job produces.

## Repository layout

```
legacy/
  redshift/ddl/stg_tables.sql        staging tables (source)
  redshift/ddl/cz_lease_snapshot.sql  content zone output table
  redshift/cz_lease_snapshot.sql      monthly build logic
  redshift/unload_lease_snapshot.sql  CSV export
  scheduler/job_config.yaml           schedule and parameters
data/
  source/*.csv                        staging table extracts (empty field = NULL)
  expected/lease_snapshot_<month_end>.csv   legacy CSV output for two month ends
docs/
  output_spec.md                      output file contract
target/
  README.md                           target platform conventions
```

## The task

1. Analyse the legacy logic and document it (lineage, joins, time rules, edge cases).
2. Rebuild the snapshot on Databricks following `target/README.md`.
3. Prove the new output matches `data/expected/` exactly for both month ends.
   Every difference must be explained.

## Rules

- Do not change anything under `legacy/` or `data/`.
- The legacy output is the reference, including any behaviour that looks like a bug.
  Reproduce it, and list anything that looks like a bug separately for the business to decide.
- There is no Databricks workspace for this trial. Validate the Spark SQL locally with
  PySpark against the CSVs in `data/source/`.
