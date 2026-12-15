"""Write the rows of export/lease_snapshot_export.sql to one CSV file per the output contract.

UTF-8, header line, '\\n' line endings, NULL as an empty field, quoting only when needed.
"""
import csv
from pathlib import Path


def write_csv(columns, rows, path):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f, lineterminator="\n", quoting=csv.QUOTE_MINIMAL)
        writer.writerow(columns)
        for row in rows:
            writer.writerow(["" if v is None else v for v in row])
    return path
