import datetime as dt
import re

import pytest

import run_local
from conftest import MONTH_ENDS
from reconcile import diff_files

EXPECTED_DIR = run_local.REPO_DIR / "data" / "expected"


@pytest.mark.parametrize("month_end", MONTH_ENDS)
def test_export_matches_legacy_byte_for_byte(exported, month_end):
    diffs = diff_files(EXPECTED_DIR / f"lease_snapshot_{month_end}.csv", exported[month_end])
    assert not diffs, "\n".join(diffs)


def test_rerun_replaces_only_that_month(spark, exported, tmp_path):
    counts_before = dict(
        spark.sql("SELECT snapshot_date, COUNT(*) FROM gold.lease_snapshot GROUP BY 1").collect()
    )
    run_local.build_gold(spark, MONTH_ENDS[0])
    counts_after = dict(
        spark.sql("SELECT snapshot_date, COUNT(*) FROM gold.lease_snapshot GROUP BY 1").collect()
    )
    assert counts_after == counts_before
    for m in MONTH_ENDS:
        assert not diff_files(EXPECTED_DIR / f"lease_snapshot_{m}.csv", run_local.export(spark, m, tmp_path))


def test_gold_table_is_partitioned_by_snapshot_date(spark, exported):
    detail = spark.sql("DESCRIBE DETAIL gold.lease_snapshot").collect()[0]
    assert detail["format"] == "delta"
    assert list(detail["partitionColumns"]) == ["snapshot_date"]


def test_add_months_matches_redshift_dateadd(spark):
    # Redshift DATEADD(month, -1, d) keeps the day, clamped to the previous month's length.
    got = spark.sql(
        "SELECT add_months(DATE'2026-11-30', -1), add_months(DATE'2026-10-31', -1), "
        "add_months(DATE'2027-03-31', -1), add_months(DATE'2028-02-29', -1)"
    ).collect()[0]
    assert list(got) == [dt.date(2026, 10, 30), dt.date(2026, 9, 30), dt.date(2027, 2, 28), dt.date(2028, 1, 29)]


def test_gold_logic_has_no_hard_coded_dates():
    sql = (run_local.TARGET_DIR / "gold" / "lease_snapshot.sql").read_text()
    code = re.sub(r"--[^\n]*", "", sql)
    assert [d for d in re.findall(r"\d{4}-\d{2}-\d{2}", code) if d != "9999-12-31"] == []
