"""Run the Databricks pipeline locally with PySpark + Delta against data/source/.

Usage:
    python target/run_local.py --month-end 2026-10-31 --month-end 2026-11-30 --out out/

Local Spark has no Unity Catalog, so the `kestrel.` catalog prefix is dropped and
`kestrel.<schema>.<table>` runs as `<schema>.<table>` in the session catalog.
"""
import argparse
import calendar
import datetime as dt
import re
import shutil
import sys
from pathlib import Path

from pyspark.sql import SparkSession

TARGET_DIR = Path(__file__).resolve().parent
REPO_DIR = TARGET_DIR.parent
SOURCE_DIR = REPO_DIR / "data" / "source"
SILVER_TABLES = ["customers", "contracts", "payments", "risk_grades", "asset_types"]

sys.path.insert(0, str(TARGET_DIR / "export"))
from write_csv import write_csv  # noqa: E402


def build_spark(warehouse_dir):
    from delta import configure_spark_with_delta_pip

    # The local session catalog is in-memory, so start from empty table storage each run.
    warehouse_dir = Path(warehouse_dir).resolve()
    shutil.rmtree(warehouse_dir / "warehouse", ignore_errors=True)
    builder = (
        SparkSession.builder.master("local[1]")
        .appName("kestrel-lease-snapshot-local")
        .config("spark.sql.extensions", "io.delta.sql.DeltaSparkSessionExtension")
        .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.delta.catalog.DeltaCatalog")
        .config("spark.sql.warehouse.dir", str(warehouse_dir / "warehouse"))
        .config("spark.sql.session.timeZone", "UTC")
        .config("spark.sql.shuffle.partitions", "1")
        .config("spark.ui.enabled", "false")
        .config("spark.ui.showConsoleProgress", "false")
    )
    spark = configure_spark_with_delta_pip(builder).getOrCreate()
    spark.sparkContext.setLogLevel("ERROR")
    return spark


def localise(sql):
    return re.sub(r"\bkestrel\.", "", sql)


def run_sql_file(spark, path, **params):
    sql = localise(Path(path).read_text())
    result = None
    for stmt in (s.strip() for s in re.split(r";[ \t]*(?:\n|$)", sql)):
        if stmt and not all(line.strip().startswith("--") for line in stmt.splitlines() if line.strip()):
            used = {k: v for k, v in params.items() if f":{k}" in stmt}
            result = spark.sql(stmt, args=used) if used else spark.sql(stmt)
    return result


def load_bronze(spark):
    for schema in ("bronze", "silver", "gold"):
        spark.sql(f"CREATE SCHEMA IF NOT EXISTS {schema}")
    for name in SILVER_TABLES:
        df = (
            spark.read.option("header", True)
            .option("inferSchema", False)
            .csv(str(SOURCE_DIR / f"{name}.csv"))
        )
        df.write.format("delta").mode("overwrite").option("overwriteSchema", True).saveAsTable(f"bronze.{name}")


def build_silver(spark):
    for name in SILVER_TABLES:
        run_sql_file(spark, TARGET_DIR / "silver" / f"{name}.sql")


def build_gold(spark, month_end):
    run_sql_file(spark, TARGET_DIR / "gold" / "lease_snapshot.sql", month_end=month_end)


def export(spark, month_end, out_dir):
    df = run_sql_file(spark, TARGET_DIR / "export" / "lease_snapshot_export.sql", month_end=month_end)
    rows = [tuple(r) for r in df.collect()]
    return write_csv(df.columns, rows, Path(out_dir) / f"lease_snapshot_{month_end}.csv")


def run_pipeline(spark, month_ends, out_dir):
    load_bronze(spark)
    build_silver(spark)
    for m in month_ends:
        build_gold(spark, m)
    return [export(spark, m, out_dir) for m in month_ends]


def month_end_arg(value):
    d = dt.date.fromisoformat(value)
    if d.day != calendar.monthrange(d.year, d.month)[1]:
        raise argparse.ArgumentTypeError(f"{value} is not the last day of its month")
    return value


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--month-end", action="append", required=True, type=month_end_arg)
    parser.add_argument("--out", default=str(REPO_DIR / "out"))
    parser.add_argument("--warehouse", default=str(REPO_DIR / ".local_spark"))
    args = parser.parse_args()
    spark = build_spark(args.warehouse)
    for path in run_pipeline(spark, args.month_end, args.out):
        print(path)


if __name__ == "__main__":
    main()
