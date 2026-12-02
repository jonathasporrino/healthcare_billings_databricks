CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.fct_faturamento_conta AS
WITH convenio AS (   -- private-plan accounts = sum of their items, so the two facts always agree
  SELECT sk_conta, 
         origem, 
         cd_hospital, 
         cd_paciente, 
         cd_plano_saude,
         MIN(dt_atendimento) AS data_atendimento,
         MAX(dt_lancamento)  AS data_fechamento,
         SUM(valor)          AS valor_total
  FROM hospital_billing.gold.fct_faturamento_item
  GROUP BY ALL
),
sus_aih AS (
  SELECT concat_ws('|', 'SUS_AIH', a.cd_hospital, a.dt_ano_fia, a.nr_fia) AS sk_conta,
         'SUS_AIH' AS origem, 
         a.cd_hospital, 
         f.cd_paciente,
         MIN(a.dt_entrada_sus) AS data_atendimento,
         MAX(a.dt_emissao)     AS data_fechamento,
         SUM(c.vl_sp_calc + c.vl_sh_calc + c.vl_an_calc) AS valor_total
  FROM hospital_billing.silver.aih a
  JOIN hospital_billing.silver.aih_calc_vlr c USING (cd_hospital, dt_ano_fia, nr_fia)
  LEFT JOIN hospital_billing.silver.fia f    USING (cd_hospital, dt_ano_fia, nr_fia)
  GROUP BY 1, 2, 3, 4
),
sus_bpa_apac AS (   -- the original summed BPA as unit x qty and left APAC out entirely
  SELECT sk_conta, 
         origem, 
         cd_hospital, 
         cd_paciente,
         MIN(dt_competencia) AS data_atendimento,
         MAX(dt_competencia) AS data_fechamento,
         SUM(valor)          AS valor_total
  FROM hospital_billing.gold.fct_faturamento_proced
  WHERE origem IN ('SUS_BPA', 'SUS_APAC')
  GROUP BY ALL
),
sus AS (
  SELECT 
        sk_conta, 
        origem, 
        cd_hospital, 
        COALESCE(pm.cd_paciente_mestre, -1) AS cd_paciente,
        data_atendimento, data_fechamento, valor_total
  FROM sus_aih s LEFT JOIN hospital_billing.silver.paciente_mestre pm USING (cd_paciente)
  UNION ALL
  SELECT 
        sk_conta, 
        origem, 
        cd_hospital, 
        cd_paciente, 
        data_atendimento, 
        data_fechamento, 
        valor_total
  FROM sus_bpa_apac
)
SELECT 
    sk_conta, 
    origem, 
    cd_hospital, 
    cd_paciente, 
    cd_plano_saude,
    data_atendimento, 
    data_fechamento, 
    valor_total,
    datediff(data_fechamento, data_atendimento) AS dias_ciclo
FROM convenio
UNION ALL
SELECT 
    sk_conta, 
    origem, 
    cd_hospital, 
    cd_paciente,
    COALESCE((SELECT MIN(cd_plano_saude) 
              FROM hospital_billing.silver.plano_saude
              WHERE tp_plano = 'SUS'), -1),
    data_atendimento, data_fechamento, valor_total,
    datediff(data_fechamento, data_atendimento)
FROM sus;
