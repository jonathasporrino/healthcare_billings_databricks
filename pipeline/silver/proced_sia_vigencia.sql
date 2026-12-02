CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.proced_sia_vigencia AS
SELECT
  TRY_CAST(cd_proced_sia AS BIGINT)                          AS cd_proced_sia,
  CAST(TRY_CAST(dt_vig_proced_sia AS TIMESTAMP) AS DATE) AS dt_inicio_vigencia,
  MAX(TRY_CAST(vl_serv_prof AS DECIMAL(12,2)))           AS vl_serv_prof,
  MAX(TRY_CAST(vl_outros AS DECIMAL(12,2)))              AS vl_outros,
  COUNT(*) > 1                                           AS flag_vigencia_duplicada
FROM hospital_billing.bronze.proced_sia_vigencia
WHERE _extract_ts = (SELECT MAX(_extract_ts) FROM hospital_billing.bronze.proced_sia_vigencia)
GROUP BY ALL;