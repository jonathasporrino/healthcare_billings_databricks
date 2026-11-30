"""Extract Oracle tables to Parquet and push them to a Unity Catalog volume.

Usage: python extract/extract_to_volume.py [--full]
Incremental tables use dt_atualizacao with a 1-day lookback; duplicates are
removed downstream by AUTO CDC. --full (run weekly) re-sends every table.
"""

import argparse, io, json, os
from datetime import datetime, timedelta
from pathlib import Path

import pandas as pd

VOLUME = "/Volumes/hospital_billing/landing/oracle_extracts"
STATE = Path(__file__).with_name("state.json")
LOOKBACK = timedelta(days=1)

# tables -> incremental column (None = always full)
TABLES = {
    "hospital": None, "plano_saude": None, "cid10": None, "proced_sia": None,
    "proced_sia_vigencia": None, "aih_calc_vlr": None,
    "paciente": "dt_atualizacao", "baa": "dt_atualizacao", "fia": "dt_atualizacao",
    "fia_tipo_plano": "dt_atualizacao",
    "cta_faturada_ext": "dt_atualizacao", "cta_faturada_ext_item": "dt_atualizacao",
    "cta_paciente_ext": "dt_atualizacao", "cta_paciente_ext_item": "dt_atualizacao",
    "cta_faturada_int": "dt_atualizacao", "cta_faturada_int_item": "dt_atualizacao",
    "cta_paciente_int": "dt_atualizacao", "cta_paciente_int_item": "dt_atualizacao",
    "aih": "dt_atualizacao", "tu_bpa_unificada": "dt_atualizacao",
    "laudo_apac": "dt_atualizacao", "laudo_pac_cobr_servico": "dt_atualizacao",
}

def read_table(conn, table, col, since):
    sql = f"SELECT * FROM {table}" # table names come from TABLES only
    params = {}
    if col and since is not None:
        sql += f"WHERE {col} > since"
        params["since"] = since
    cur = conn.cursor()
    cur.execute(sql, params)
    cols = [d[0].lower() for d in cur.description]
    # object dtype keeps ints as ints when a column has nulls ( pandas would make then 2025.0)
    return pd.DataFrame(cur.fetchall(), columns=cols, dtype=object)


def run(conn, upload, full, now=None):
    now = now or datetime.now()
    state = json.loads(STATE.read_text()) if STATE.exists() else {}
    run_id = f"{now:%Y%m%dT%H%M%S}"
    manifest = {"run_id": run_id, "run_ts": now.isoformat(), "mode": "full" if full else "incr", "tables": []}
    for table, col in TABLES.items():
        last = state.get(table)
        since = None if full or last is None else datetime.fromisoformat(last) - LOOKBACK
        df = read_table(conn, table, col, since)
        mode = "incr" if since is not None else "full"
        manifest["tables"].append({"table": table, "rows": len(df), "mode": mode})
        if df.empty:
            continue
        # watermark from the typed column, then text everywhere: avoids int/float drift between files
        wm = pd.to_datetime(df[col]).max() if col else None
        df = df.astype("string")
        df["_extract_ts"] = now
        df["_extract_mode"] = mode
        buf = io.BytesIO()
        df.to_parquet(buf, index=False)
        path = f"{VOLUME}/{table}/load_date={now:%Y-%m-%d}/{table}_{run_id}_{mode}.parquet"
        upload(path, buf.getvalue())
        if col:  #move the watermark only after a successful upload
            state[table] = wm.isoformat()
    upload(f"{VOLUME}/_runs/run_{run_id}.json", json.dumps(manifest).encode())
    STATE.write_text(json.dumps(state, indent=2))
    return manifest

if __name__ == "__main__":
    import oracledb
    from databricks.sdk import WorkspaceClient

    ap = argparse.ArgumentParser()
    ap.add_argument("--full", action="store_true")
    args = ap.parse_args()
    w = WorkspaceClient(profile="hb")
    conn = oracledb.connect(user="healthcare", password=os.environ["APP_USER_PASSWORD"],
                            dsn="localhost:1521/FREEPDB1")
    m = run(conn, lambda p, b: w.files.upload(p, io.BytesIO(b), overwrite=True), args.full)
    print(json.dumps(m, indent=2))        