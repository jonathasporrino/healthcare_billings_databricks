CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.fct_faturamento_proced AS
WITH precos AS (   -- price valid on each date, not just the latest (fixes the original)
  SELECT cd_proced_sia, dt_inicio_vigencia,
         COALESCE(date_sub(LEAD(dt_inicio_vigencia) OVER (PARTITION BY cd_proced_sia
                                                          ORDER BY dt_inicio_vigencia), 1),
                  DATE'9999-12-31')          AS dt_fim_vigencia,
         vl_serv_prof + vl_outros            AS vl_unitario
  FROM hospital_billing.silver.proced_sia_vigencia
),
base_sus AS (
  SELECT concat_ws('|', 'SUS_AIH', a.cd_hospital, a.dt_ano_fia, a.nr_fia) AS sk_conta,
         'SUS_AIH' AS origem, a.cd_hospital, f.cd_paciente, a.cd_cid,
         c.cd_ssm AS cd_procedimento, a.dt_entrada_sus AS dt_competencia,
         c.qt_ato_prof AS quantidade, a.cd_sit_conta
  FROM hospital_billing.silver.aih a
  JOIN hospital_billing.silver.aih_calc_vlr c USING (cd_hospital, dt_ano_fia, nr_fia)
  LEFT JOIN hospital_billing.silver.fia f    USING (cd_hospital, dt_ano_fia, nr_fia)
  UNION ALL
  SELECT concat_ws('|', 'SUS_BPA', b.baa_cd_hospital, b.dt_ano_baa, b.nr_baa),
         'SUS_BPA', b.baa_cd_hospital, e.cd_paciente, b.cd_cid,
         b.cd_proced_sia, b.dt_atend, b.qt_proced_sia, b.cd_sit_conta
  FROM hospital_billing.silver.tu_bpa_unificada b
  LEFT JOIN hospital_billing.silver.baa e
    ON e.cd_hospital = b.baa_cd_hospital AND e.dt_ano_baa = b.dt_ano_baa AND e.nr_baa = b.nr_baa
  UNION ALL
  SELECT concat_ws('|', 'SUS_APAC', l.cd_hospital, l.dt_ano_laudo_apac, l.nr_laudo_apac),
         'SUS_APAC', l.cd_hospital, l.cd_paciente, l.cd_cid,
         l.cd_proced_sia, s.dt_competencia, s.qt_proced_sia_realizado, 'FAT'
  FROM hospital_billing.silver.laudo_apac l
  JOIN hospital_billing.silver.laudo_pac_cobr_servico s
    USING (cd_hospital, dt_ano_laudo_apac, nr_laudo_apac)
)
SELECT
  b.sk_conta, b.origem, b.cd_hospital,
  COALESCE(pm.cd_paciente_mestre, -1)       AS cd_paciente,
  COALESCE(b.cd_cid, 'N/I')                 AS cd_cid,
  COALESCE(b.cd_procedimento, -1)           AS cd_procedimento,
  b.dt_competencia,
  b.cd_sit_conta,
  SUM(b.quantidade)                         AS quantidade,
  SUM(b.quantidade * p.vl_unitario)         AS valor,
  bool_or(p.vl_unitario IS NULL)            AS is_sem_preco
FROM base_sus b
LEFT JOIN precos p
  ON p.cd_proced_sia = b.cd_procedimento
 AND b.dt_competencia BETWEEN p.dt_inicio_vigencia AND p.dt_fim_vigencia
LEFT JOIN hospital_billing.silver.paciente_mestre pm ON pm.cd_paciente = b.cd_paciente
GROUP BY ALL;
