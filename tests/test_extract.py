import io, json, sqlite3, sys, warnings
from datetime import datetime
from pathlib import Path

import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "extract"))
import extract_to_volume as ex  # noqa: E402

warnings.filterwarnings("ignore", category=DeprecationWarning)


def test_full_then_incremental_then_full(tmp_path):
    ex.STATE = tmp_path / "state.json"
    c = sqlite3.connect(":memory:")
    for t in ex.TABLES:
        c.execute(f"CREATE TABLE {t} (id INTEGER, dt_atualizacao TEXT)")
        c.executemany(f"INSERT INTO {t} VALUES (?,?)", [(1, "2026-11-01 10:00:00"), (2, "2026-11-10 10:00:00")])
    sent = {}
    up = lambda p, b: sent.__setitem__(p, b)
    T = lambda m: {x["table"]: {"rows": x["rows"], "mode": x["mode"]} for x in m["tables"]}

    m1 = ex.run(c, up, full=False, now=datetime(2026, 11, 20, 8))
    assert all(v == {"rows": 2, "mode": "full"} for v in T(m1).values())
    assert json.loads(ex.STATE.read_text())["baa"].startswith("2026-11-10T10:00")

    c.execute("INSERT INTO baa VALUES (3,'2026-11-21 09:00:00')")
    c.execute("INSERT INTO baa VALUES (4,'2026-11-09 23:00:00')")  # inside the 1-day lookback
    sent.clear()
    m2 = ex.run(c, up, full=False, now=datetime(2026, 11, 22, 8))
    assert T(m2)["baa"] == {"rows": 3, "mode": "incr"}
    assert T(m2)["hospital"]["mode"] == "full"
    assert T(m2)["fia"] == {"rows": 1, "mode": "incr"}
    p = next(k for k in sent if "/baa/" in k)
    assert p == "/Volumes/hospital_billing/landing/oracle_extracts/baa/load_date=2026-11-22/baa_20261122T080000_incr.parquet"
    df = pd.read_parquet(io.BytesIO(sent[p]))
    assert set(df.id) == {"2", "3", "4"} and set(df._extract_mode) == {"incr"}
    assert str(df.id.dtype) in ("string", "object") and str(df._extract_ts.dtype).startswith("datetime64")
    assert "/Volumes/hospital_billing/landing/oracle_extracts/_runs/run_20261122T080000.json" in sent

    m3 = ex.run(c, up, full=True, now=datetime(2026, 11, 23, 8))
    assert T(m3)["baa"] == {"rows": 4, "mode": "full"}


def test_int_column_with_nulls_stays_integer_text(tmp_path):
    ex.STATE = tmp_path / "state.json"
    c = sqlite3.connect(":memory:")
    for t in ex.TABLES:
        c.execute(f"CREATE TABLE {t} (nr_fia INTEGER, dt_atualizacao TEXT)")
    c.executemany("INSERT INTO laudo_apac VALUES (?, ?)", [(2025, "2026-11-01 10:00:00"), (None, "2026-11-01 10:00:00")])
    sent = {}
    ex.run(c, lambda p, b: sent.__setitem__(p, b), full=True, now=datetime(2026, 11, 20, 8))
    df = pd.read_parquet(io.BytesIO(next(v for k, v in sent.items() if "/laudo_apac/" in k)))
    assert list(df.nr_fia) == ["2025", None] or (df.nr_fia.iloc[0] == "2025" and pd.isna(df.nr_fia.iloc[1]))
