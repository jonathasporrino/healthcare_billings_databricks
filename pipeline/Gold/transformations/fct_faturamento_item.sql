CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.fct_faturamento_item AS
WITH cabecalhos AS (
  SELECT 'BAA_CONVENIO' AS origem, 'FATURADA' AS tipo_conta, * FROM hospital_billing.silver.cta_faturada_ext
  UNION ALL SELECT 'BAA_CONVENIO', 'PACIENTE', * FROM hospital_billing.silver.cta_paciente_ext
  UNION ALL SELECT 'FIA_CONVENIO', 'FATURADA', * FROM hospital_billing.silver.cta_faturada_int
  UNION ALL SELECT 'FIA_CONVENIO', 'PACIENTE', * FROM hospital_billing.silver.cta_paciente_int
),
itens AS (
  SELECT 'BAA_CONVENIO' AS origem, 'FATURADA' AS tipo_conta, * FROM hospital_billing.silver.cta_faturada_ext_item
  UNION ALL SELECT 'BAA_CONVENIO', 'PACIENTE', * FROM hospital_billing.silver.cta_paciente_ext_item
  UNION ALL SELECT 'FIA_CONVENIO', 'FATURADA', * FROM hospital_billing.silver.cta_faturada_int_item
  UNION ALL SELECT 'FIA_CONVENIO', 'PACIENTE', * FROM hospital_billing.silver.cta_paciente_int_item
),
plano_principal AS (   -- one plan per FIA (defect 14)
  SELECT cd_hospital, dt_ano_fia, nr_fia, min_by(cd_plano_saude, dt_atualizacao) AS cd_plano_saude
  FROM hospital_billing.silver.fia_tipo_plano
  GROUP BY cd_hospital, dt_ano_fia, nr_fia
),
episodios AS (
  SELECT 'BAA_CONVENIO' AS origem, cd_hospital, dt_ano_baa AS dt_ano, nr_baa AS nr_episodio,
         cd_paciente, cd_plano_saude, dt_atendimento AS dt_inicio
  FROM hospital_billing.silver.baa
  UNION ALL
  SELECT 'FIA_CONVENIO', f.cd_hospital, f.dt_ano_fia, f.nr_fia,
         f.cd_paciente, pp.cd_plano_saude, f.dt_baixa
  FROM hospital_billing.silver.fia f
  LEFT JOIN plano_principal pp USING (cd_hospital, dt_ano_fia, nr_fia)
)
SELECT
  concat_ws('|', h.origem, h.cd_hospital, h.dt_ano, h.nr_episodio) AS sk_conta,
  h.origem,
  h.tipo_conta,
  h.cd_hospital,
  COALESCE(pm.cd_paciente_mestre, -1)        AS cd_paciente,
  COALESCE(e.cd_plano_saude, -1)             AS cd_plano_saude,
  h.cd_sit_conta,
  i.dt_lancamento,
  i.ds_lancamento                            AS ds_item,
  i.tp_lancamento,
  i.qt_lancamento                            AS quantidade,
  CASE WHEN i.tp_lancamento = 'DESCONTO' THEN -abs(i.vl_lancamento) ELSE i.vl_lancamento END AS valor,
  ROW_NUMBER() OVER (PARTITION BY i.origem, i.tipo_conta, i.nr_cta, i.ds_lancamento,
                                  i.dt_lancamento, i.qt_lancamento, i.vl_lancamento
                     ORDER BY i.nr_item) > 1 AS is_lancamento_duplicado,
  COALESCE(i.vl_lancamento, 0) = 0 OR COALESCE(i.qt_lancamento, 0) = 0 AS is_valor_zero,
  i.qt_lancamento > 10 * percentile_approx(i.qt_lancamento, 0.5)
                         OVER (PARTITION BY i.ds_lancamento)         AS is_qtd_outlier,
  i.dt_lancamento < e.dt_inicio                                      AS is_lancamento_antes_atendimento,
  e.dt_inicio                                                        AS dt_atendimento
FROM itens i
JOIN cabecalhos h   ON h.origem = i.origem AND h.tipo_conta = i.tipo_conta AND h.nr_cta = i.nr_cta
LEFT JOIN episodios e ON e.origem = h.origem AND e.cd_hospital = h.cd_hospital
                     AND e.dt_ano = h.dt_ano AND e.nr_episodio = h.nr_episodio
LEFT JOIN hospital_billing.silver.paciente_mestre pm ON pm.cd_paciente = e.cd_paciente;
