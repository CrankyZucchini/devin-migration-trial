import sys
from pathlib import Path

import pytest

TARGET_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TARGET_DIR))
sys.path.insert(0, str(TARGET_DIR / "tests"))

import run_local  # noqa: E402

MONTH_ENDS = ["2026-10-31", "2026-11-30"]


@pytest.fixture(scope="session")
def spark(tmp_path_factory):
    session = run_local.build_spark(tmp_path_factory.mktemp("spark"))
    yield session
    session.stop()


@pytest.fixture(scope="session")
def exported(spark, tmp_path_factory):
    out_dir = tmp_path_factory.mktemp("out")
    paths = run_local.run_pipeline(spark, MONTH_ENDS, out_dir)
    return dict(zip(MONTH_ENDS, paths))
