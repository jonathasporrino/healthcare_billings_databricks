-- SUS billing: AIH (admissions), BPA (outpatient production), APAC (high-cost reports).
CREATE TEMPORARY VIEW aih_clean (
  CONSTRAINT pk_presente      EXPECT (cd_hospital IS NOT NULL AND dt_ano_fia IS NOT NULL AND nr_fia IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT status_conhecido EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)                                        AS dt_ano_fia,
  TRY_CAST(nr_fia AS BIGINT)                                         AS nr_fia,
  trim(nr_aih)                                                       AS nr_aih,
  nullif(upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')), '')      AS cd_cid,
  CAST(TRY_CAST(dt_entrada_sus AS TIMESTAMP) AS DATE)                AS dt_entrada_sus,
  CAST(TRY_CAST(dt_emissao AS TIMESTAMP) AS DATE)                    AS dt_emissao,
  CASE upper(trim(id_situacao_aih))
    WHEN 'L' THEN 'FAT' WHEN 'B' THEN 'BLO'
    WHEN 'A' THEN 'ABE' WHEN 'O' THEN 'ABE' WHEN 'R' THEN 'ABE'
    WHEN 'F' THEN 'ABE' WHEN 'N' THEN 'ABE' WHEN 'C' THEN 'ABE'
    ELSE 'DESCONHECIDO'
  END                                                                AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.aih);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.aih
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW aih_cdc AS AUTO CDC INTO hospital_billing.silver.aih
FROM STREAM(aih_clean)
KEYS (cd_hospital, dt_ano_fia, nr_fia)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW tu_bpa_unificada_clean (
  CONSTRAINT pk_presente       EXPECT (nr_seq_bpa IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT valor_unitario    EXPECT (vl_unit_proced IS NOT NULL),
  CONSTRAINT status_conhecido  EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(nr_seq_bpa AS BIGINT)                                     AS nr_seq_bpa,
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(baa_cd_hospital AS BIGINT)                                AS baa_cd_hospital,
  TRY_CAST(dt_ano_baa AS INT)                                        AS dt_ano_baa,
  TRY_CAST(nr_baa AS BIGINT)                                         AS nr_baa,
  TRY_CAST(cd_proced_sia AS BIGINT)                                  AS cd_proced_sia,
  nullif(upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')), '')      AS cd_cid,
  CAST(TRY_CAST(dt_atend AS TIMESTAMP) AS DATE)                      AS dt_atend,
  TRY_CAST(qt_proced_sia AS INT)                                     AS qt_proced_sia,
  TRY_CAST(vl_unit_proced AS DECIMAL(12,2))                          AS vl_unit_proced,
  CASE upper(trim(id_situacao))
    WHEN 'L' THEN 'FAT' WHEN 'O' THEN 'ABE' WHEN 'D' THEN 'ABE' WHEN 'N' THEN 'ABE'
    ELSE 'DESCONHECIDO'
  END                                                                AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.tu_bpa_unificada);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.tu_bpa_unificada
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW tu_bpa_unificada_cdc AS AUTO CDC INTO hospital_billing.silver.tu_bpa_unificada
FROM STREAM(tu_bpa_unificada_clean)
KEYS (nr_seq_bpa)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW laudo_apac_clean (
  CONSTRAINT pk_presente EXPECT (cd_hospital IS NOT NULL AND dt_ano_laudo_apac IS NOT NULL AND nr_laudo_apac IS NOT NULL) ON VIOLATION DROP ROW
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(dt_ano_laudo_apac AS INT)                                 AS dt_ano_laudo_apac,
  TRY_CAST(nr_laudo_apac AS BIGINT)                                  AS nr_laudo_apac,
  TRY_CAST(dt_ano_fia AS INT)                                        AS dt_ano_fia,
  TRY_CAST(nr_fia AS BIGINT)                                         AS nr_fia,
  TRY_CAST(cd_paciente AS BIGINT)                                    AS cd_paciente,
  TRY_CAST(cd_proced_sia AS BIGINT)                                  AS cd_proced_sia,
  nullif(upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')), '')      AS cd_cid,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.laudo_apac);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.laudo_apac
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW laudo_apac_cdc AS AUTO CDC INTO hospital_billing.silver.laudo_apac
FROM STREAM(laudo_apac_clean)
KEYS (cd_hospital, dt_ano_laudo_apac, nr_laudo_apac)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW laudo_pac_cobr_servico_clean (
  CONSTRAINT pk_presente EXPECT (cd_hospital IS NOT NULL AND nr_laudo_apac IS NOT NULL AND dt_competencia IS NOT NULL) ON VIOLATION DROP ROW
) AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)                                    AS cd_hospital,
  TRY_CAST(dt_ano_laudo_apac AS INT)                                 AS dt_ano_laudo_apac,
  TRY_CAST(nr_laudo_apac AS BIGINT)                                  AS nr_laudo_apac,
  CAST(TRY_CAST(dt_competencia AS TIMESTAMP) AS DATE)                AS dt_competencia,
  TRY_CAST(qt_proced_sia_realizado AS INT)                           AS qt_proced_sia_realizado,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)                AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.laudo_pac_cobr_servico);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.laudo_pac_cobr_servico
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW laudo_pac_cobr_servico_cdc AS AUTO CDC INTO hospital_billing.silver.laudo_pac_cobr_servico
FROM STREAM(laudo_pac_cobr_servico_clean)
KEYS (cd_hospital, dt_ano_laudo_apac, nr_laudo_apac, dt_competencia)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);
