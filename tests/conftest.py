import re
from decimal import Decimal
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="session")
def spark():
    from pyspark.sql import SparkSession
    s = (SparkSession.builder.master("local[1]")
         .config("spark.ui.enabled", "false")
         .config("spark.sql.shuffle.partitions", "1").getOrCreate())
    s.sparkContext.setLogLevel("ERROR")
    yield s
    s.stop()


def local_names(sql):
    """hospital_billing.<schema>.<table> -> <schema>_<table> (local Spark has no 3-level names)."""
    return re.sub(r"hospital_billing\.(bronze|silver|gold|ops)\.", r"\1_", sql)


def make_view(spark, name, schema, rows):
    from pyspark.sql.types import DecimalType, _parse_datatype_string
    st = _parse_datatype_string(schema)
    dec = [isinstance(f.dataType, DecimalType) for f in st.fields]
    rows = [tuple(Decimal(str(v)) if d and v is not None else v for v, d in zip(r, dec)) for r in rows]
    spark.createDataFrame(rows, st).createOrReplaceTempView(name)


def run_pipeline_sql(spark, path):
    """Run the materialized views of a pipeline SQL file as local temp views."""
    sql = local_names((ROOT / path).read_text())
    for stmt in [s.strip() for s in re.split(r";\s*\n", sql) if s.strip()]:
        stmt = re.sub(r"CREATE OR REFRESH MATERIALIZED VIEW (\w+)\s*(COMMENT '[^']*')?\s*AS",
                      r"CREATE OR REPLACE TEMP VIEW \1 AS", stmt)
        spark.sql(stmt.rstrip(";"))


def run_silver_file(spark, path):
    """Emulate a silver pipeline file locally: cleaning views (DROP ROW expectations applied),
    AUTO CDC as 'latest row per key' (SCD 2 adds open __START_AT/__END_AT), MVs as temp views."""
    from pyspark.sql import functions as F
    from pyspark.sql.window import Window
    sql = local_names((ROOT / path).read_text())
    sql = re.sub(r"STREAM\((\w+)\)", r"\1", sql)
    sql = "\n".join(l for l in sql.splitlines() if not l.strip().startswith("--"))
    for stmt in [s.strip() for s in re.split(r";\s*\n", sql) if s.strip()]:
        stmt = stmt.rstrip(";")
        if m := re.match(r"CREATE TEMPORARY VIEW (\w+) \((.*?)\n\) AS\s*\n(SELECT.*)", stmt, re.S):
            name, cons, body = m.groups()
            drops = re.findall(r"EXPECT \((.*)\) ON VIOLATION DROP ROW", cons)
            where = f" WHERE {' AND '.join(f'({d})' for d in drops)}" if drops else ""
            spark.sql(f"CREATE OR REPLACE TEMP VIEW {name} AS SELECT * FROM ({body}){where}")
        elif stmt.startswith("CREATE OR REFRESH STREAMING TABLE"):
            continue
        elif m := re.match(r"CREATE FLOW \w+ AS AUTO CDC INTO (\w+)\s+FROM (\w+)\s+KEYS \(([^)]*)\)\s+"
                           r"SEQUENCE BY (\w+)\s+COLUMNS \* EXCEPT \(([^)]*)\)(.*)", stmt, re.S):
            target, src, keys, seq, excl, rest = m.groups()
            w = Window.partitionBy(*[k.strip() for k in keys.split(",")]).orderBy(F.col(seq).desc())
            df = spark.table(src).withColumn("_rn", F.row_number().over(w)).where("_rn = 1")
            if "SCD TYPE 2" in rest:
                df = df.withColumn("__START_AT", F.col(seq)).withColumn("__END_AT", F.lit(None).cast("timestamp"))
            df.drop("_rn", *[c.strip() for c in excl.split(",")]).createOrReplaceTempView(target)
        else:
            stmt = re.sub(r"CREATE OR REFRESH MATERIALIZED VIEW (\w+)\s*(COMMENT '[^']*')?\s*AS",
                          r"CREATE OR REPLACE TEMP VIEW \1 AS", stmt)
            spark.sql(stmt)
