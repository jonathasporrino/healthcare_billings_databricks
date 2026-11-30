"""Whole chain on one laptop: seed -> source DB -> extractor -> Parquet -> bronze -> silver -> gold -> checks.

SQLite stands in for Oracle and local Spark for Databricks, so this proves the files fit together,
not that Oracle or the pipeline runtime accept them.
"""
import re
import sqlite3
import sys
import warnings
from datetime import date, datetime

import pytest
import yaml

from conftest import ROOT, local_names, run_pipeline_sql, run_silver_file

sys.path.insert(0, str(ROOT / "onprem" / "generator"))
sys.path.insert(0, str(ROOT / "extract"))
import extract_to_volume as ex  # noqa: E402
import seed  # noqa: E402

warnings.filterwarnings("ignore", category=DeprecationWarning)
SILVER = ["referencia.sql", "proced_sia_vigencia.sql", "paciente.sql", "episodios.sql",
          "contas.sql", "itens.sql", "sus.sql", "conformance.sql"]
GOLD = ["dimensions.sql", "fct_faturamento_item.sql", "fct_faturamento_proced.sql",
        "fct_faturamento_conta.sql", "ops_quarentena.sql"]


@pytest.fixture(scope="module")
def lake(spark, tmp_path_factory):
    tmp = tmp_path_factory.mktemp("lake")
    db = sqlite3.connect(":memory:")
    db.executescript((ROOT / "onprem/sql/01_ddl.sql").read_text().replace("DEFAULT SYSDATE", ""))
    seed.load(db, seed.inject_defects(seed.generate(scale=0.02, end=date(2026, 11, 22))))

    ex.STATE = tmp / "state.json"
    files = {}
    ex.run(db, lambda p, b: files.__setitem__(p, b), full=False, now=datetime(2026, 11, 23, 6))
    for path, data in files.items():
        if path.endswith(".parquet"):
            table = path.split("/")[-3]
            local = tmp / f"{table}.parquet"
            local.write_bytes(data)
            (spark.read.parquet(str(local))
             .selectExpr("*", f"'{path}' AS _source_file", "current_timestamp() AS _ingested_at")
             .createOrReplaceTempView(f"bronze_{table}"))
    for f in SILVER:
        run_silver_file(spark, f"pipeline/silver/{f}")
    for f in GOLD:
        run_pipeline_sql(spark, f"pipeline/gold/{f}")
    return spark


def one(spark, sql):
    return spark.sql(sql).collect()[0]


def test_checks_pass_on_realistic_data(lake):
    for s in local_names((ROOT / "tests/checks.sql").read_text()).split(";"):
        if "SELECT" in s:
            lake.sql(s).collect()   # raises if a rule breaks


def test_silver_fixes_the_defects(lake):
    assert one(lake, "SELECT count(*) c FROM silver_cta_faturada_ext WHERE cd_sit_conta NOT IN "
                     "('ABE','FAT','ENC','BLO','PAG','DESCONHECIDO')").c == 0
    assert one(lake, "SELECT count(*) c FROM silver_baa WHERE cd_cid RLIKE '[^A-Z0-9]'").c == 0
    assert one(lake, "SELECT count(DISTINCT ds_plano_saude) c FROM silver_plano_saude WHERE cd_plano_saude IN (101,102,103)").c == 3
    assert one(lake, "SELECT count(DISTINCT nm_plano) c FROM gold_dim_plano_saude WHERE cd_plano_saude IN (101,102,103)").c == 1


def test_gold_shape(lake):
    assert {r.origem for r in lake.sql("SELECT DISTINCT origem FROM gold_fct_faturamento_conta").collect()} == {
        "BAA_CONVENIO", "FIA_CONVENIO", "SUS_AIH", "SUS_BPA", "SUS_APAC"}
    assert one(lake, "SELECT count(*) c FROM gold_fct_faturamento_item WHERE tp_lancamento = 'DESCONTO' AND valor > 0").c == 0
    assert one(lake, "SELECT count(*) c FROM gold_fct_faturamento_item WHERE is_lancamento_duplicado").c > 0
    assert one(lake, "SELECT count(*) c FROM gold_dim_paciente").c < one(lake, "SELECT count(*) c FROM silver_paciente").c
    assert one(lake, "SELECT count(*) c FROM gold_fct_faturamento_proced WHERE is_sem_preco").c > 0
    assert one(lake, "SELECT count(*) c FROM ops_itens_orfaos").c > 0


def test_metric_views_compute(lake):
    for b in re.findall(r"\$\$(.*?)\$\$", (ROOT / "semantic/metric_views.sql").read_text(), re.S):
        y = yaml.safe_load(b)
        t = lambda s: local_names(s)
        frm = f"{t(y['source'])} source " + " ".join(
            f"LEFT JOIN {t(j['source'])} {j['name']} ON {j.get('on', j.get(True))}" for j in y["joins"])
        dims = ", ".join(f"{f['expr']} AS `{f['name']}`" for f in y["fields"])
        meas = ", ".join(f"{m['expr']} AS `{m['name']}`" for m in y["measures"])
        lake.sql(f"SELECT {dims}, {meas} FROM {frm} GROUP BY ALL").collect()
    fat = one(lake, "SELECT sum(valor) v FROM gold_fct_faturamento_item").v
    assert fat and fat > 0


def test_dashboard_datasets_run(lake):
    """Each dataset runs on the gold data. MEASURE() is emulated: every metric view becomes a view
    with its source columns plus its fields, and MEASURE(`x`) is replaced by the measure's expression."""
    measures = {}
    for b in re.findall(r"\$\$(.*?)\$\$", (ROOT / "semantic/metric_views.sql").read_text(), re.S):
        y = yaml.safe_load(b)
        frm = f"{local_names(y['source'])} source " + " ".join(
            f"LEFT JOIN {local_names(j['source'])} {j['name']} ON {j.get('on', j.get(True))}" for j in y["joins"])
        cols = {c.lower() for c in lake.table(local_names(y["source"])).columns}
        dims = ", ".join(f"{f['expr']} AS `{f['name']}`" for f in y["fields"] if f["name"].lower() not in cols)
        view = local_names(re.search(r"VIEW (\S+)\s*\nWITH METRICS", (ROOT / "semantic/metric_views.sql").read_text()
                                     .split(b)[0].rsplit("CREATE", 1)[1]).group(1))
        lake.sql(f"CREATE OR REPLACE TEMP VIEW {view} AS SELECT source.*, {dims} FROM {frm}")
        measures.update({m["name"]: m["expr"] for m in y["measures"]})
    files = sorted((ROOT / "dashboards/datasets").glob("*.sql"))
    assert len(files) == 7
    for f in files:
        sql = local_names(f.read_text())
        sql = re.sub(r"MEASURE\(`([^`]+)`\)", lambda m: f"({measures[m.group(1)]})", sql)
        sql = sql.replace(":data_inicio", "DATE'2000-01-01'").replace(":data_fim", "DATE'2100-01-01'")
        rows = lake.sql(sql).collect()
        assert rows, f.name
    top = lake.sql(local_names((ROOT / "dashboards/datasets/pacientes_alto_valor.sql").read_text())
                   .replace(":data_inicio", "DATE'2000-01-01'").replace(":data_fim", "DATE'2100-01-01'")).collect()[0]
    assert 0.2 < float(top.receita_alto_valor_pct) < 1   # a real share now, not the old constant


def test_data_issues_queries_run(lake):
    md = (ROOT / "docs/data-issues.md").read_text()
    for block in re.findall(r"```sql\n(.*?)```", md, re.S):
        for stmt in [s for s in local_names(block).split(";") if "SELECT" in s]:
            assert lake.sql(stmt).collect()
