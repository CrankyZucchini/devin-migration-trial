-- Kestrel Leasing (fictional) - export the snapshot as one CSV for the downstream risk system
UNLOAD ('SELECT * FROM cz.lease_snapshot
         WHERE snapshot_date = ''{{month_end}}''
         ORDER BY contract_id')
TO 's3://kestrel-legacy-exports/risk_feed/lease_snapshot_{{month_end}}_'
IAM_ROLE 'arn:aws:iam::000000000000:role/kestrel-unload'
CSV
HEADER
PARALLEL OFF
ALLOWOVERWRITE;
