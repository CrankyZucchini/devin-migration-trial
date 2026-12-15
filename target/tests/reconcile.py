"""Compare an exported CSV with the legacy reference: bytes first, then cell by cell."""
import csv
from pathlib import Path


def diff_files(expected_path, actual_path):
    expected_bytes = Path(expected_path).read_bytes()
    actual_bytes = Path(actual_path).read_bytes()
    if expected_bytes == actual_bytes:
        return []

    def read(path):
        with open(path, encoding="utf-8", newline="") as f:
            rows = list(csv.reader(f))
        return rows[0], {r[1]: r for r in rows[1:]}

    diffs = []
    exp_header, exp_rows = read(expected_path)
    act_header, act_rows = read(actual_path)
    if exp_header != act_header:
        diffs.append(f"header: expected {exp_header} got {act_header}")
    for key in sorted(exp_rows.keys() - act_rows.keys()):
        diffs.append(f"{key}: missing from actual")
    for key in sorted(act_rows.keys() - exp_rows.keys()):
        diffs.append(f"{key}: unexpected in actual")
    for key in sorted(exp_rows.keys() & act_rows.keys()):
        for col, e, a in zip(exp_header, exp_rows[key], act_rows[key]):
            if e != a:
                diffs.append(f"{key}.{col}: expected {e!r} got {a!r}")
    if not diffs:
        diffs.append("cell values match but bytes differ (order, line endings, quoting or encoding)")
    return diffs
