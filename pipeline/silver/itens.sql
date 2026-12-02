-- The 4 item tables in one shape (gold unions them by position).
-- Columns, in order: nr_cta, nr_item, dt_lancamento, ds_lancamento, tp_lancamento, qt_lancamento, vl_lancamento

CREATE TEMPORARY VIEW cta_faturada_ext_item_clean (
  CONSTRAINT pk_presente    EXPECT (nr_cta IS NOT NULL AND nr_item IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT valor_presente EXPECT (vl_lancamento IS NOT NULL),
  CONSTRAINT data_plausivel EXPECT (dt_lancamento BETWEEN DATE'2000-01-01' AND DATE'2098-12-31'),
  CONSTRAINT valor_nao_zero EXPECT (vl_lancamento <> 0 AND qt_lancamento <> 0)
) AS
SELECT
  TRY_CAST(nr_cta_faturada_ext AS BIGINT)                          AS nr_cta,
  TRY_CAST(nr_item AS INT)                                     AS nr_item,
  CAST(TRY_CAST(dt_lancamento AS TIMESTAMP) AS DATE)           AS dt_lancamento,
  regexp_replace(trim(ds_lancamento), ' +', ' ')               AS ds_lancamento,
  CASE WHEN upper(trim(ds_lancamento)) LIKE 'DESC%' THEN 'DESCONTO' ELSE 'ITEM' END AS tp_lancamento,
  TRY_CAST(qt_lancamento AS DECIMAL(12,3))                     AS qt_lancamento,
  TRY_CAST(vl_lancamento AS DECIMAL(14,2))                     AS vl_lancamento,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_faturada_ext_item);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_faturada_ext_item
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_faturada_ext_item_cdc AS AUTO CDC INTO hospital_billing.silver.cta_faturada_ext_item
FROM STREAM(cta_faturada_ext_item_clean)
KEYS (nr_cta, nr_item)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_paciente_ext_item_clean (
  CONSTRAINT pk_presente    EXPECT (nr_cta IS NOT NULL AND nr_item IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT valor_presente EXPECT (vl_lancamento IS NOT NULL),
  CONSTRAINT data_plausivel EXPECT (dt_lancamento BETWEEN DATE'2000-01-01' AND DATE'2098-12-31'),
  CONSTRAINT valor_nao_zero EXPECT (vl_lancamento <> 0 AND qt_lancamento <> 0)
) AS
SELECT
  TRY_CAST(nr_cta_paciente_ext AS BIGINT)                          AS nr_cta,
  TRY_CAST(nr_item AS INT)                                     AS nr_item,
  CAST(TRY_CAST(dt_lancamento AS TIMESTAMP) AS DATE)           AS dt_lancamento,
  regexp_replace(trim(ds_lancamento), ' +', ' ')               AS ds_lancamento,
  CASE WHEN upper(trim(ds_lancamento)) LIKE 'DESC%' THEN 'DESCONTO' ELSE 'ITEM' END AS tp_lancamento,
  TRY_CAST(qt_lancamento AS DECIMAL(12,3))                     AS qt_lancamento,
  TRY_CAST(vl_lancamento AS DECIMAL(14,2))                     AS vl_lancamento,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_paciente_ext_item);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_paciente_ext_item
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_paciente_ext_item_cdc AS AUTO CDC INTO hospital_billing.silver.cta_paciente_ext_item
FROM STREAM(cta_paciente_ext_item_clean)
KEYS (nr_cta, nr_item)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_faturada_int_item_clean (
  CONSTRAINT pk_presente    EXPECT (nr_cta IS NOT NULL AND nr_item IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT valor_presente EXPECT (vl_lancamento IS NOT NULL),
  CONSTRAINT data_plausivel EXPECT (dt_lancamento BETWEEN DATE'2000-01-01' AND DATE'2098-12-31'),
  CONSTRAINT valor_nao_zero EXPECT (vl_lancamento <> 0 AND qt_lancamento <> 0)
) AS
SELECT
  TRY_CAST(nr_cta_faturada_int AS BIGINT)                          AS nr_cta,
  TRY_CAST(nr_item AS INT)                                     AS nr_item,
  CAST(TRY_CAST(dt_lancamento AS TIMESTAMP) AS DATE)           AS dt_lancamento,
  regexp_replace(trim(ds_lancamento), ' +', ' ')               AS ds_lancamento,
  CASE WHEN upper(trim(ds_lancamento)) LIKE 'DESC%' THEN 'DESCONTO' ELSE 'ITEM' END AS tp_lancamento,
  TRY_CAST(qt_lancamento AS DECIMAL(12,3))                     AS qt_lancamento,
  TRY_CAST(vl_lancamento AS DECIMAL(14,2))                     AS vl_lancamento,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_faturada_int_item);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_faturada_int_item
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_faturada_int_item_cdc AS AUTO CDC INTO hospital_billing.silver.cta_faturada_int_item
FROM STREAM(cta_faturada_int_item_clean)
KEYS (nr_cta, nr_item)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);

CREATE TEMPORARY VIEW cta_paciente_int_item_clean (
  CONSTRAINT pk_presente    EXPECT (nr_cta IS NOT NULL AND nr_item IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT valor_presente EXPECT (vl_lancamento IS NOT NULL),
  CONSTRAINT data_plausivel EXPECT (dt_lancamento BETWEEN DATE'2000-01-01' AND DATE'2098-12-31'),
  CONSTRAINT valor_nao_zero EXPECT (vl_lancamento <> 0 AND qt_lancamento <> 0)
) AS
SELECT
  TRY_CAST(nr_cta_paciente_int AS BIGINT)                          AS nr_cta,
  TRY_CAST(nr_item AS INT)                                     AS nr_item,
  CAST(TRY_CAST(dt_lancamento AS TIMESTAMP) AS DATE)           AS dt_lancamento,
  regexp_replace(trim(ds_lancamento), ' +', ' ')               AS ds_lancamento,
  CASE WHEN upper(trim(ds_lancamento)) LIKE 'DESC%' THEN 'DESCONTO' ELSE 'ITEM' END AS tp_lancamento,
  TRY_CAST(qt_lancamento AS DECIMAL(12,3))                     AS qt_lancamento,
  TRY_CAST(vl_lancamento AS DECIMAL(14,2))                     AS vl_lancamento,
  _extract_ts
FROM STREAM(hospital_billing.bronze.cta_paciente_int_item);

CREATE OR REFRESH STREAMING TABLE hospital_billing.silver.cta_paciente_int_item
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported');

CREATE FLOW cta_paciente_int_item_cdc AS AUTO CDC INTO hospital_billing.silver.cta_paciente_int_item
FROM STREAM(cta_paciente_int_item_clean)
KEYS (nr_cta, nr_item)
SEQUENCE BY _extract_ts
COLUMNS * EXCEPT (_extract_ts);
