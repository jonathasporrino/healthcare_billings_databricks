CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_data AS
SELECT
  d                                   AS data,
  year(d)                             AS ano,
  quarter(d)                          AS trimestre,
  month(d)                            AS mes,
  day(d)                              AS dia,
  year(d) * 100 + month(d)            AS ano_mes_num,
  date_format(d, 'yyyy-MM')           AS ano_mes,
  element_at(array('Janeiro','Fevereiro','Março','Abril','Maio','Junho','Julho',
                   'Agosto','Setembro','Outubro','Novembro','Dezembro'), month(d)) AS nome_mes,
  element_at(array('Jan','Fev','Mar','Abr','Mai','Jun',
                   'Jul','Ago','Set','Out','Nov','Dez'), month(d)) AS mes_abrev,
  weekday(d) + 1                      AS dia_semana,   -- 1 = Monday
  element_at(array('Segunda','Terça','Quarta','Quinta',
                   'Sexta','Sábado','Domingo'), weekday(d) + 1) AS nome_dia_semana,
  weekday(d) < 5                      AS dia_util,
  trunc(d, 'MM')                      AS inicio_mes,
  last_day(d)                         AS fim_mes
FROM (SELECT explode(sequence(DATE'2024-01-01', DATE'2027-12-31', INTERVAL 1 DAY)) AS d);

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_hospital AS
SELECT 
    cd_hospital, 
    ds_hospital AS nm_hospital 
FROM hospital_billing.silver.hospital
UNION ALL SELECT -1, 'NÃO INFORMADO';

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_paciente AS
SELECT 
    p.cd_paciente, 
    p.nm_paciente, 
    p.dt_nascimento, 
    p.tp_sexo,
    CASE WHEN p.cpf IS NOT NULL
         THEN concat('***.***.', substr(p.cpf, 7, 3), '-', substr(p.cpf, 10, 2)) 
    END AS cpf_mascarado,
    p.flag_nascimento_invalido
FROM hospital_billing.silver.paciente p
JOIN hospital_billing.silver.paciente_mestre m
  ON m.cd_paciente = p.cd_paciente AND m.cd_paciente = m.cd_paciente_mestre
WHERE p.__END_AT IS NULL
UNION ALL SELECT -1, 'NÃO IDENTIFICADO', NULL, NULL, NULL, FALSE;

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_plano_saude AS
SELECT p.cd_plano_saude,
       COALESCE(m.nm_plano_conformado, upper(trim(p.ds_plano_saude))) AS nm_plano,
       upper(trim(p.ds_plano_saude))                                   AS ds_plano_origem,
       p.tp_plano
FROM hospital_billing.silver.plano_saude p
LEFT JOIN hospital_billing.silver.plan_mapping m ON m.cd_plano_saude = p.cd_plano_saude
UNION ALL SELECT -1, 'NÃO INFORMADO', NULL, NULL;

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_procedimento AS
SELECT cd_proced_sia AS cd_procedimento, ds_proced_sia AS nm_procedimento
FROM hospital_billing.silver.proced_sia
UNION ALL SELECT -1, 'NÃO INFORMADO';

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.gold.dim_cid AS
SELECT cd_cid, ds_cid, substr(cd_cid, 1, 1) AS capitulo_letra FROM hospital_billing.silver.cid10
UNION ALL SELECT 'N/I', 'NÃO INFORMADO', NULL;
