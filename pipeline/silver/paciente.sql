CREATE TEMPORARY VIEW paciente_clean (
  CONSTRAINT pk_presente       EXPECT (cd_paciente IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT nascimento_valido EXPECT (NOT flag_nascimento_invalido),
  CONSTRAINT cpf_presente      EXPECT (cpf IS NOT NULL)
) AS
SELECT
  TRY_CAST(cd_paciente AS BIGINT)                              AS cd_paciente,
  initcap(regexp_replace(trim(nm_paciente), ' +', ' '))    AS nm_paciente,
  CASE WHEN nasc BETWEEN DATE'1901-01-01' AND current_date() THEN nasc END AS dt_nascimento,
  nasc IS NOT NULL AND NOT nasc BETWEEN DATE'1901-01-01' AND current_date() AS flag_nascimento_invalido,
  upper(trim(tp_sexo))                                     AS tp_sexo,
  nullif(regexp_replace(nr_cpf, '[^0-9]', ''), '')         AS cpf,
  CAST(TRY_CAST(dt_atualizacao AS TIMESTAMP) AS DATE)      AS dt_atualizacao,
  _extract_ts
FROM (
  SELECT *, CAST(TRY_CAST(dt_nascimento AS TIMESTAMP) AS DATE) AS nasc
  FROM STREAM(hospital_billing.bronze.paciente)
);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.paciente
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW paciente_cdc AS AUTO CDC INTO hospital_billing.silver.paciente
FROM STREAM(paciente_clean)
KEYS (cd_paciente)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts)
STORED AS SCD TYPE 2
TRACK HISTORY ON * EXCEPT (dt_atualizacao);