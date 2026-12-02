-- Full-snapshot tables: each materialized view keeps only the latest extract,
-- so rows deleted at the source disappear here too.
CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.hospital AS
SELECT TRY_CAST(cd_hospital AS BIGINT) AS cd_hospital, 
trim(ds_hospital) AS ds_hospital
FROM hospital_billing.bronze.hospital
WHERE _extract_ts = (SELECT MAX(_extract_ts) FROM hospital_billing.bronze.hospital);

-- Plan names stay as the source wrote them; gold conforms them (defect 8)
CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.plano_saude AS
SELECT TRY_CAST(cd_plano_saude AS BIGINT) AS cd_plano_saude, 
ds_plano_saude, 
upper(trim(tp_plano)) AS tp_plano
FROM hospital_billing.bronze.plano_saude
WHERE _extract_ts = (SELECT MAX(_extract_ts) FROM hospital_billing.bronze.plano_saude);

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.cid10 AS
SELECT upper(regexp_replace(cd_cid, '[^A-Za-z0-9]', '')) AS cd_cid, trim(ds_cid) AS ds_cid
FROM hospital_billing.bronze.cid10
WHERE _extract_ts = (SELECT MAX(_extract_ts) FROM hospital_billing.bronze.cid10);

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.proced_sia AS
SELECT TRY_CAST(cd_proced_sia AS BIGINT) AS cd_proced_sia, trim(ds_proced_sia) AS ds_proced_sia
FROM hospital_billing.bronze.proced_sia
WHERE _extract_ts = (SELECT MAX(_extract_ts) FROM hospital_billing.bronze.proced_sia);

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.aih_calc_vlr AS
SELECT
  TRY_CAST(cd_hospital AS BIGINT)          AS cd_hospital,
  TRY_CAST(dt_ano_fia AS INT)              AS dt_ano_fia,
  TRY_CAST(nr_fia AS BIGINT)               AS nr_fia,
  TRY_CAST(cd_ssm AS BIGINT)               AS cd_ssm,
  TRY_CAST(qt_ato_prof AS INT)             AS qt_ato_prof,
  TRY_CAST(vl_sp_calc AS DECIMAL(12,2))    AS vl_sp_calc,
  TRY_CAST(vl_sh_calc AS DECIMAL(12,2))    AS vl_sh_calc,
  TRY_CAST(vl_an_calc AS DECIMAL(12,2))    AS vl_an_calc
FROM hospital_billing.bronze.aih_calc_vlr
WHERE _extract_ts = (
    SELECT MAX(_extract_ts) 
    FROM hospital_billing.bronze.aih_calc_vlr);
