CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.paciente_mestre
COMMENT 'Maps every patient code to one master code per CPF (defect 5)' AS
SELECT cd_paciente,
       CASE WHEN cpf IS NULL THEN cd_paciente
            ELSE MIN(cd_paciente) OVER (PARTITION BY cpf) END AS cd_paciente_mestre
FROM hospital_billing.silver.paciente
WHERE __END_AT IS NULL;

CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.silver.plan_mapping
COMMENT 'Hand-kept mapping of duplicated plan names (defect 8), codes come from your seed' AS
SELECT * FROM VALUES
  (101, 'UNIMED'), (102, 'UNIMED'), (103, 'UNIMED')
AS t(cd_plano_saude, nm_plano_conformado);
