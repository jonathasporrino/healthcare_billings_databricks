CREATE OR REFRESH MATERIALIZED VIEW hospital_billing.ops.itens_orfaos
COMMENT 'Item lines whose account header does not exist (defect 10)' AS
SELECT 'cta_faturada_ext_item' AS tabela, i.nr_cta, i.nr_item
FROM hospital_billing.silver.cta_faturada_ext_item i
LEFT ANTI JOIN hospital_billing.silver.cta_faturada_ext h ON h.nr_cta = i.nr_cta
UNION ALL
SELECT 'cta_paciente_ext_item', i.nr_cta, i.nr_item
FROM hospital_billing.silver.cta_paciente_ext_item i
LEFT ANTI JOIN hospital_billing.silver.cta_paciente_ext h ON h.nr_cta = i.nr_cta
UNION ALL
SELECT 'cta_faturada_int_item', i.nr_cta, i.nr_item
FROM hospital_billing.silver.cta_faturada_int_item i
LEFT ANTI JOIN hospital_billing.silver.cta_faturada_int h ON h.nr_cta = i.nr_cta
UNION ALL
SELECT 'cta_paciente_int_item', i.nr_cta, i.nr_item
FROM hospital_billing.silver.cta_paciente_int_item i
LEFT ANTI JOIN hospital_billing.silver.cta_paciente_int h ON h.nr_cta = i.nr_cta;
