-- Outpatient visits (BAA), admissions (FIA) and the plan(s) of each admission.
CREATE TEMPORARY VIEW baa_clean (
  CONSTRAINT pk_presente       EXPECT (cd_hospital IS NOT NULL AND dt_ano_baa IS NOT NULL AND nr_baa IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT paciente_presente EXPECT (cd_paciente IS NOT NULL),
  CONSTRAINT cid_presente      EXPECT (cd_cid IS NOT NULL)
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(dt_ano_baa AS INT)                                        AS dt_ano_baa,
  TRY_CAST(nr_baa AS BIGINT)                                         AS nr_baa,
  TRY_CAST(cd_paciente AS BIGINT)                                    AS cd_paciente,
  TRY_CAST(cd_plano_saude AS BIGINT)                                 AS cd_plano_saude,
  nullif(upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')), '')      AS cd_cid,
  CAST(TRY_CAST(dt_atendimento AS TIMESTAMP) AS DATE)                AS dt_atendimento,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.baa);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.baa
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW baa_cdc AS AUTO CDC INTO hospital_billing.silver.baa
FROM STREAM(baa_clean)
KEYS (cd_hospital, dt_ano_baa, nr_baa)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW fia_clean (
  CONSTRAINT pk_presente          EXPECT (cd_hospital IS NOT NULL AND dt_ano_fia IS NOT NULL AND nr_fia IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT paciente_presente    EXPECT (cd_paciente IS NOT NULL),
  CONSTRAINT alta_apos_internacao EXPECT (dt_baixa >= dt_internacao)
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)                                        AS dt_ano_fia,
  TRY_CAST(nr_fia AS BIGINT)                                         AS nr_fia,
  TRY_CAST(cd_paciente AS BIGINT)                                    AS cd_paciente,
  nullif(upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')), '')      AS cd_cid,
  CAST(TRY_CAST(dt_internacao AS TIMESTAMP) AS DATE)                 AS dt_internacao,
  CAST(TRY_CAST(dt_baixa AS TIMESTAMP) AS DATE)                      AS dt_baixa,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.fia);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.fia
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW fia_cdc AS AUTO CDC INTO hospital_billing.silver.fia
FROM STREAM(fia_clean)
KEYS (cd_hospital, dt_ano_fia, nr_fia)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

-- dt_atualizacao stays a timestamp: gold picks the first plan of each FIA by it (defect 14)
CREATE TEMPORARY VIEW fia_tipo_plano_clean (
  CONSTRAINT pk_presente EXPECT (cd_hospital IS NOT NULL AND dt_ano_fia IS NOT NULL AND nr_fia IS NOT NULL AND cd_plano_saude IS NOT NULL) ON VIOLATION DROP ROW
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)            AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)                AS dt_ano_fia,
  TRY_CAST(nr_fia AS BIGINT)                 AS nr_fia,
  TRY_CAST(cd_plano_saude AS BIGINT)         AS cd_plano_saude,
  TRY_CAST(dt_atualizacao AS TIMESTAMP)      AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.fia_tipo_plano);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.fia_tipo_plano
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW fia_tipo_plano_cdc AS AUTO CDC INTO hospital_billing.silver.fia_tipo_plano
FROM STREAM(fia_tipo_plano_clean)
KEYS (cd_hospital, dt_ano_fia, nr_fia, cd_plano_saude)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);
