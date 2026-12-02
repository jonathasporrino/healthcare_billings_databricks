# pipeline/bronze/bronze_tables.py
from pyspark import pipelines as dp
from pyspark.sql import functions as F

LANDING = spark.conf.get("landing_path")
TABLES = [
    "hospital", "paciente", "plano_saude", "cid10", "proced_sia", "proced_sia_vigencia", "baa", "fia", "fia_tipo_plano", "cta_faturada_ext", "cta_faturada_ext_item", "cta_paciente_ext", "cta_paciente_ext_item",
    "cta_faturada_int", "cta_faturada_int_item", "cta_paciente_int", "cta_paciente_int_item",
    "aih", "aih_calc_vlr", "tu_bpa_unificada", "laudo_apac", "laudo_pac_cobr_servico",
]

def bronze(table):
    @dp.table(name=f"hospital_billing.bronze.{table}",
            comment=f"Raw oracle extracts of {table}; append-only, all colums text",
            table_properties={"delta.feature.timestampNtz": "supported"})
    def _():
        return (spark.readStream.format("cloudFiles")
                                        .option("cloudFiles.format", "parquet")
                                        .load(f"{LANDING}/{table}")
                                        .select("*", 
                                        F.col("_metadata.file_path").alias("_source_file"),
                                        F.current_timestamp().alias("_ingested_at")
                                        ))
for t in TABLES:
    bronze(t)