-- The 4 private-plan account headers in one shape (gold unions them by position).
-- Columns, in order: nr_cta, cd_hospital, dt_ano, nr_episodio, cd_sit_conta, dt_atualizacao

CREATE TEMPORARY VIEW cta_faturada_ext_clean (
  CONSTRAINT pk_presente      EXPECT (nr_cta IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT status_conhecido EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(nr_cta_faturada_ext AS BIGINT)                       AS nr_cta,
  TRY_CAST(baa_cd_hospital AS BIGINT)                   AS cd_hospital,
  TRY_CAST(dt_ano_baa AS INT)                          AS dt_ano,
  TRY_CAST(nr_baa AS BIGINT)                           AS nr_episodio,
  CASE upper(trim(cd_sit_conta))
      WHEN 'PG' THEN 'PAG'
      WHEN 'PAG' THEN 'PAG' WHEN 'ABE' THEN 'ABE' WHEN 'FAT' THEN 'FAT'
      WHEN 'ENC' THEN 'ENC' WHEN 'BLO' THEN 'BLO'
      ELSE 'DESCONHECIDO'
    END AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)         AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_faturada_ext);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_faturada_ext
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_faturada_ext_cdc AS AUTO CDC INTO hospital_billing.silver.cta_faturada_ext
FROM STREAM(cta_faturada_ext_clean)
KEYS (nr_cta)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_paciente_ext_clean (
  CONSTRAINT pk_presente      EXPECT (nr_cta IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT status_conhecido EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(nr_cta_paciente_ext AS BIGINT)                       AS nr_cta,
  TRY_CAST(baa_cd_hospital AS BIGINT)                   AS cd_hospital,
  TRY_CAST(dt_ano_baa AS INT)                          AS dt_ano,
  TRY_CAST(nr_baa AS BIGINT)                           AS nr_episodio,
  CASE upper(trim(cd_sit_conta))
      WHEN 'PG' THEN 'PAG'
      WHEN 'PAG' THEN 'PAG' WHEN 'ABE' THEN 'ABE' WHEN 'FAT' THEN 'FAT'
      WHEN 'ENC' THEN 'ENC' WHEN 'BLO' THEN 'BLO'
      ELSE 'DESCONHECIDO'
    END AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)         AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_paciente_ext);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_paciente_ext
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_paciente_ext_cdc AS AUTO CDC INTO hospital_billing.silver.cta_paciente_ext
FROM STREAM(cta_paciente_ext_clean)
KEYS (nr_cta)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_faturada_int_clean (
  CONSTRAINT pk_presente      EXPECT (nr_cta IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT status_conhecido EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(nr_cta_faturada_int AS BIGINT)                       AS nr_cta,
  TRY_CAST(fia_cd_hospital AS BIGINT)                   AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)                          AS dt_ano,
  TRY_CAST(nr_fia AS BIGINT)                           AS nr_episodio,
  CASE upper(trim(cd_sit_conta))
      WHEN 'PG' THEN 'PAG'
      WHEN 'PAG' THEN 'PAG' WHEN 'ABE' THEN 'ABE' WHEN 'FAT' THEN 'FAT'
      WHEN 'ENC' THEN 'ENC' WHEN 'BLO' THEN 'BLO'
      ELSE 'DESCONHECIDO'
    END AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)         AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_faturada_int);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_faturada_int
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_faturada_int_cdc AS AUTO CDC INTO hospital_billing.silver.cta_faturada_int
FROM STREAM(cta_faturada_int_clean)
KEYS (nr_cta)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_paciente_int_clean (
  CONSTRAINT pk_presente      EXPECT (nr_cta IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT status_conhecido EXPECT (cd_sit_conta <> 'DESCONHECIDO')
) AS
SELECT
  TRY_CAST(nr_cta_paciente_int AS BIGINT)                       AS nr_cta,
  TRY_CAST(fia_cd_hospital AS BIGINT)                   AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)                          AS dt_ano,
  TRY_CAST(nr_fia AS BIGINT)                           AS nr_episodio,
  CASE upper(trim(cd_sit_conta))
      WHEN 'PG' THEN 'PAG'
      WHEN 'PAG' THEN 'PAG' WHEN 'ABE' THEN 'ABE' WHEN 'FAT' THEN 'FAT'
      WHEN 'ENC' THEN 'ENC' WHEN 'BLO' THEN 'BLO'
      ELSE 'DESCONHECIDO'
    END AS cd_sit_conta,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)         AS dt_atualizacao,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_paciente_int);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_paciente_int
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_paciente_int_cdc AS AUTO CDC INTO hospital_billing.silver.cta_paciente_int
FROM STREAM(cta_paciente_int_clean)
KEYS (nr_cta)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);
