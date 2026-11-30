-- Run with sqlplus, not a GUI script runner (they split at the first nested END; -> ORA-00900):
-- docker exec -i onprem-oracle-1 bash -c 'sqlplus -s healthcare/"$APP_USER_PASSWORD"@//localhost/FREEPDB1' < 02_procedures.sql
create or replace procedure
    prc_avancar_status (p_data IN DATE) as
    type 
    t_tabs is table of varchar(30);
    v_tabs t_tabs := t_tabs('cta_faturada_ext', 'cta_paciente_ext',
                            'cta_faturada_int','cta_paciente_int');
begin
    for i in 1 .. v_tabs.count loop
        -- ABE -> FAT (3% go to BLO), about 3 days after the last change
        execute immediate 'update ' || v_tabs(i) || '
            set cd_sit_conta =
                case when dbms_random.value < 0.03
                     then ''BLO''
                     else ''FAT''
                     end,
            dt_atualizacao = :d1
        where cd_sit_conta = ''ABE''
            and dt_atualizacao <= :d2 - 3
            and dbms_random.value < 0.7' using p_data, p_data;
        -- FAT -> ENC after 5 days; BLO -> FAT after 10 days 
        execute immediate 'update ' || v_tabs(i) || '
            set cd_sit_conta = decode(cd_sit_conta, 
                                      ''FAT'', 
                                      ''ENC'',
                                      ''BLO'',
                                      ''FAT'' ),
            dt_atualizacao = :d1
        where ((cd_sit_conta = ''FAT'' 
        AND dt_atualizacao <= :d2 - 5)
        OR (cd_sit_conta = ''BLO'' 
        AND dt_atualizacao <= :d3 - 10))
        AND DBMS_RANDOM.VALUE < 0.6' USING p_data, p_data, p_data;
    -- ENC -> PAG after 20 days. Defects: 1% written as 'Pag',
    -- 1% changed without touching dt_atualizacao (incremental extract misses it)
    EXECUTE IMMEDIATE 'UPDATE ' || v_tabs(i) || '
       SET cd_sit_conta = CASE 
                            WHEN DBMS_RANDOM.VALUE < 0.01
                            then ''Pag''
                            else ''PAG''
                            end,
            dt_atualizacao = case
                                when dbms_random.value <0.01
                                then dt_atualizacao
                                else :d1
                                end
        where cd_sit_conta = ''ENC''
            and dt_atualizacao <= :d2 - 20
            and dbms_random.value < 0.4'
        using p_data, p_data;
    end loop;
    commit;
end prc_avancar_status;
/

--SHOW ERRORS PROCEDURE prc_avancar_status;

-- On the 1st of each month, about 5% of SIA procedures get a new price (2% to 10% higher).
CREATE OR REPLACE PROCEDURE 
    prc_reajustar_precos (p_data IN DATE) AS
BEGIN
  INSERT INTO proced_sia_vigencia (
    cd_proced_sia, 
    dt_vig_proced_sia, 
    vl_serv_prof, 
    vl_outros)
  SELECT cd_proced_sia, TRUNC(p_data),
         ROUND(vl_serv_prof * DBMS_RANDOM.VALUE(1.02, 1.10), 2),
         ROUND(vl_outros * DBMS_RANDOM.VALUE(1.02, 1.10), 2)
  FROM (
    SELECT cd_proced_sia, 
    vl_serv_prof, 
    vl_outros,
    ROW_NUMBER() OVER (
        PARTITION BY cd_proced_sia 
        ORDER BY dt_vig_proced_sia DESC) AS rn
        FROM proced_sia_vigencia)
  WHERE rn = 1
    AND DBMS_RANDOM.VALUE < 0.05;
END prc_reajustar_precos;
/

--SHOW ERRORS PROCEDURE prc_reajustar_precos

-- One business day: new patients, outpatient visits (BAA), admissions discharged today (FIA),
-- their private-plan accounts and items, SUS records (BPA, AIH, APAC), with the Phase 2 defects.
-- Item descriptions and unit prices are sampled from the history written by seed.py.
CREATE OR REPLACE PROCEDURE 
    prc_gerar_dia (p_data IN DATE) AS
    TYPE t_txt IS TABLE OF VARCHAR2(200);
    TYPE t_num IS TABLE OF NUMBER;
    v_ext_desc  t_txt;  
    v_ext_preco t_num;   -- item mix of outpatient accounts
    v_int_desc  t_txt;  
    v_int_preco t_num;   -- item mix of inpatient accounts
    v_cids      t_txt;
    v_planos    t_num;                       -- private plans
    v_procs     t_num;
    v_onco      t_num;                       -- oncology procedures (APAC)
    v_max_pac   NUMBER;
    v_ano       NUMBER := EXTRACT(YEAR FROM p_data);
    v_h         NUMBER;  
    v_pac  NUMBER;  
    v_nr   NUMBER;  
    v_plano NUMBER;  
    v_plano2 NUMBER;
    v_proc      NUMBER;  
    v_seq  NUMBER;  
    v_qt   NUMBER;  
    v_preco NUMBER;  
    v_ano_ep NUMBER;
    v_cid       VARCHAR2(10);  
    v_txt VARCHAR2(20);  
    v_cpf VARCHAR2(20);  
    v_sexo CHAR(1);
    v_dt        DATE;    
    v_nasc DATE;
  FUNCTION f_r 
  RETURN NUMBER IS 
  BEGIN RETURN DBMS_RANDOM.VALUE; 
  END;
FUNCTION f_ri (p_lo NUMBER,
   p_hi NUMBER) RETURN NUMBER IS
  BEGIN 
  RETURN 
  TRUNC(DBMS_RANDOM.VALUE(p_lo, 
    p_hi + 1)); 
END;
  FUNCTION f_hospital 
  RETURN NUMBER IS v NUMBER := DBMS_RANDOM.VALUE;
  BEGIN RETURN 
    CASE WHEN v < 0.5 
         THEN 1 
         WHEN v < 0.8 
         THEN 2 
         ELSE 3 
    END; 
END;
  FUNCTION f_paciente RETURN NUMBER IS                      -- defect 10: 0.3% unknown patient
  BEGIN RETURN 
    CASE WHEN f_r < 0.003 
         THEN 9000000 + f_ri(1, 9999) 
         ELSE f_ri(1, v_max_pac) 
    END; 
END;
  FUNCTION f_cid RETURN VARCHAR2 IS v VARCHAR2(10) := v_cids(f_ri(1, v_cids.COUNT));
  BEGIN                                                     -- defect 9: 10% badly formatted
    IF f_r < 0.10 
    AND LENGTH(v) > 3 
    THEN v := LOWER(SUBSTR(v, 1, 3) || '.' || SUBSTR(v, 4)); 
    END IF;
    RETURN v;
  END;
  FUNCTION f_preco (p_proc NUMBER) RETURN NUMBER IS v NUMBER;  -- price valid on p_data
  BEGIN
    SELECT MAX(vl_serv_prof + vl_outros) 
           KEEP (DENSE_RANK LAST ORDER BY dt_vig_proced_sia)
      INTO v FROM proced_sia_vigencia
     WHERE cd_proced_sia = p_proc 
     AND dt_vig_proced_sia <= p_data;
    RETURN v;
  END;
  PROCEDURE itens 
    (p_tab VARCHAR2, 
    p_nr NUMBER, 
    p_base DATE, 
    p_desc t_txt, 
    p_preco t_num) IS
    v_i NUMBER; 
     v_q NUMBER;  
     v_v NUMBER;  
     v_d VARCHAR2(200);  
     v_dl DATE;  
     v_nr_it NUMBER;
  BEGIN
    FOR k IN 1 .. f_ri(3, 15) LOOP
      v_i  := f_ri(1, p_desc.COUNT);
      v_d  := p_desc(v_i);
      v_q  := f_ri(1, 4);
      v_v  := ROUND(v_q * p_preco(v_i), 2);
      v_dl := TRUNC(p_base) + f_ri(0, 5);
      v_nr_it := p_nr;
      IF f_r < 0.04 THEN                                    -- defect 1: discount, 4 spellings
        v_d := CASE f_ri(1, 4) 
            WHEN 1 THEN 'Desconto' 
            WHEN 2 THEN 'DESCONTO' 
            WHEN 3 THEN ' desconto ' 
            ELSE 'Desc.' 
        END;
        v_q := 1;
        v_v := ROUND(v_v * 0.1, 2) + 1;
      END IF;
      IF f_r < 0.03 
        THEN v_v := 0; 
      END IF;                  -- defect 3: zero value
      IF f_r < 0.005 
        THEN v_q := v_q * 100; 
      END IF;         -- defect 4: quantity typo
      IF f_r < 0.01 
        THEN v_dl := v_dl - f_ri(3, 10); 
      END IF;  -- defect 12: before attendance
      IF f_r < 0.005 
        THEN v_nr_it := 900000000 + f_ri(1, 99999999); 
      END IF;  -- defect 10: orphan
      EXECUTE IMMEDIATE 'INSERT INTO ' || p_tab || '_item VALUES (:1, :2, :3, :4, :5, :6, :7)'
        USING v_nr_it, 
              k, 
              v_dl, 
              v_d, 
              v_q, 
              v_v, 
              p_data;
      IF f_r < 0.02 THEN                                    -- defect 2: posted twice, new nr_item
        EXECUTE IMMEDIATE 'INSERT INTO ' || p_tab || '_item VALUES (:1, :2, :3, :4, :5, :6, :7)'
          USING v_nr_it, 
                k + 100, 
                v_dl, 
                v_d, 
                v_q, 
                v_v, 
                p_data;
      END IF;
    END LOOP;
  END;
  PROCEDURE conta (p_tab VARCHAR2, 
            p_hosp NUMBER, 
            p_ano NUMBER, 
            p_ep NUMBER, 
            p_base DATE,
            p_desc t_txt, 
            p_preco t_num) IS
    v_cta NUMBER;
  BEGIN
    EXECUTE IMMEDIATE 'SELECT NVL(MAX(nr_' || p_tab || '), 0) + 1 FROM ' || p_tab
      INTO v_cta;
    EXECUTE IMMEDIATE 'INSERT INTO ' || p_tab || ' VALUES (:1, :2, :3, :4, ''ABE'', :5)'
      USING v_cta, 
        p_hosp, 
        p_ano, 
        p_ep, 
        p_data;
    itens(p_tab, 
        v_cta, 
        p_base, 
        p_desc, 
        p_preco);
  END;
BEGIN
  SELECT ds_lancamento, 
        vl_lancamento / qt_lancamento BULK 
        COLLECT INTO v_ext_desc, 
            v_ext_preco
    FROM cta_faturada_ext_item SAMPLE (1)
   WHERE qt_lancamento > 0 
        AND vl_lancamento > 0 
        AND UPPER(TRIM(ds_lancamento)) NOT LIKE 'DESC%'
   FETCH FIRST 500 ROWS ONLY;
  SELECT ds_lancamento, 
        vl_lancamento / qt_lancamento BULK 
        COLLECT INTO v_int_desc, 
        v_int_preco
    FROM cta_faturada_int_item SAMPLE (5)
   WHERE qt_lancamento > 0 
        AND vl_lancamento > 0 
        AND UPPER(TRIM(ds_lancamento)) 
        NOT LIKE 'DESC%'
   FETCH FIRST 500 ROWS ONLY;
  IF v_ext_desc.COUNT = 0 
    OR v_int_desc.COUNT = 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'No item history: run onprem/generator/seed.py first');
  END IF;
  SELECT cd_cid BULK COLLECT INTO v_cids 
  FROM cid10;
  SELECT cd_plano_saude BULK COLLECT INTO v_planos 
  FROM plano_saude 
  WHERE tp_plano <> 'SUS';
  SELECT cd_proced_sia BULK COLLECT INTO v_procs 
  FROM proced_sia;
  SELECT cd_proced_sia BULK COLLECT INTO v_onco 
  FROM proced_sia 
  WHERE TO_CHAR(cd_proced_sia) LIKE '304%';
  SELECT MAX(cd_paciente) INTO v_max_pac 
  FROM paciente 
  WHERE cd_paciente < 9000000;
  -- New patients (3 to 8 a day), CPF null in 5% (defect 6)
  FOR i IN 1 .. f_ri(3, 8) LOOP
    v_max_pac := v_max_pac + 1;
    v_nasc := ADD_MONTHS(TRUNC(p_data), -f_ri(1, 1080));
    v_sexo := CASE WHEN f_r < 0.5 
            THEN 'F' 
            ELSE 'M' 
        END;
    v_cpf  := CASE WHEN f_r < 0.05 
            THEN NULL 
            ELSE LPAD(f_ri(0, 99999999999), 11, '0') 
        END;
    v_txt  := LPAD(f_ri(0, 999999999999999), 15, '0');
    INSERT INTO paciente (cd_paciente, 
        nm_paciente, 
        dt_nascimento, 
        tp_sexo, 
        nr_cpf, nr_cns, 
        dt_atualizacao)
    SELECT v_max_pac, 
           a.nome || ' ' || b.sobrenome, 
           v_nasc, 
           v_sexo, 
           v_cpf, 
           v_txt, 
           p_data
      FROM (SELECT REGEXP_SUBSTR(TRIM(nm_paciente), 
            '^\S+') AS nome
              FROM paciente SAMPLE (1) 
              FETCH FIRST 1 ROWS ONLY) a,
           (SELECT REGEXP_SUBSTR(TRIM(nm_paciente), 
                '\S+$') AS sobrenome
              FROM paciente SAMPLE (1) 
              FETCH FIRST 1 ROWS ONLY) b;
  END LOOP;
  -- Registration fixes: a missing birth date gets filled in (gives silver SCD 2 a real change)
  v_nasc := ADD_MONTHS(TRUNC(p_data), 
  -f_ri(12, 1000));
  UPDATE paciente 
  SET dt_nascimento = v_nasc, 
      dt_atualizacao = p_data
   WHERE dt_nascimento IS NULL AND ROWNUM <= 2;
  -- Outpatient visits (BAA): 30% SUS -> BPA lines; private -> accounts + items
  FOR i IN 1 .. f_ri(50, 80) 
  LOOP
    v_h := f_hospital;  
    v_pac := f_paciente;  
    v_cid := f_cid;
    v_dt := TRUNC(p_data) + DBMS_RANDOM.VALUE(7, 22) / 24;
    v_plano := CASE WHEN f_r < 0.30 
               THEN 1 
               ELSE v_planos(f_ri(1, v_planos.COUNT)) 
            END;
    SELECT NVL(MAX(nr_baa), 
           0) + 1 INTO v_nr 
    FROM baa 
    WHERE cd_hospital = v_h 
        AND dt_ano_baa = v_ano;
    INSERT INTO baa VALUES 
        (v_h, 
        v_ano, 
        v_nr, 
        v_pac, 
        v_plano, 
        v_cid, 
        v_dt, 
        p_data);
    IF v_plano = 1 
        THEN
      FOR k IN 1 .. f_ri(1, 6) LOOP
        v_proc  := v_procs(f_ri(1, v_procs.COUNT));
        v_qt    := f_ri(1, 3);
        v_preco := CASE WHEN f_r < 0.10 
                   THEN NULL 
                   ELSE ROUND(f_preco(v_proc), 2) 
                END;  -- 10% no unit value
        SELECT NVL(MAX(nr_seq_bpa), 
            0) + 1 INTO v_seq 
        FROM tu_bpa_unificada;
        INSERT INTO tu_bpa_unificada
        VALUES (v_seq, 
            v_h, 
            v_h, 
            v_ano, 
            v_nr, 
            v_proc, 
            v_cid, 
            TRUNC(p_data), 
            v_qt, 
            v_preco, 
            'O', 
            p_data);
      END LOOP;
    ELSE
      conta('cta_faturada_ext', 
      v_h, 
      v_ano, 
      v_nr, 
      v_dt, 
      v_ext_desc, 
      v_ext_preco);
    IF f_r < 0.20 THEN
        conta('cta_paciente_ext', 
        v_h, 
        v_ano, 
        v_nr, 
        v_dt, 
        v_ext_desc, 
        v_ext_preco);
      END IF;
    END IF;
  END LOOP;
  -- Admissions discharged today (FIA): 65% SUS -> AIH; private -> accounts + items
  FOR i IN 1 .. f_ri(10, 16) LOOP
    v_h := f_hospital;  
    v_pac := f_paciente;  
    v_cid := f_cid;
    v_dt := TRUNC(p_data) - f_ri(1, 15) + DBMS_RANDOM.VALUE(7, 22) / 24;   -- admission
    v_ano_ep := EXTRACT(YEAR FROM v_dt);
    v_plano  := CASE WHEN f_r < 0.65 
                     THEN 1 
                     ELSE v_planos(f_ri(1, v_planos.COUNT)) 
                END;
    v_plano2 := v_planos(f_ri(1, v_planos.COUNT));
    SELECT NVL(MAX(nr_fia), 0) + 1 INTO v_nr 
    FROM fia 
    WHERE cd_hospital = v_h 
        AND dt_ano_fia = v_ano_ep;
    INSERT INTO fia VALUES (v_h, 
        v_ano_ep, 
        v_nr, 
        v_pac, 
        v_cid, 
        v_dt, 
        TRUNC(p_data) + 18 / 24, p_data);
    INSERT INTO fia_tipo_plano VALUES (v_h, 
        v_ano_ep, 
        v_nr, 
        v_plano, 
        p_data);
    IF f_r < 0.02 THEN                                      -- defect 14: a second plan
      INSERT INTO fia_tipo_plano VALUES (v_h, 
        v_ano_ep, 
        v_nr, 
        v_plano2, 
        p_data + 1 / 24);
    END IF;
    IF v_plano = 1 THEN
      v_txt := LPAD(f_ri(0, 9999999999999), 13, '0');
      v_seq := f_ri(1, 10);
      INSERT INTO aih VALUES (v_h, 
        v_ano_ep, 
        v_nr, 
        v_txt, 
        v_cid, 
        v_dt, 
        TRUNC(p_data) + v_seq, 
        'A', 
        p_data);
      FOR k IN 1 .. f_ri(1, 3) LOOP
        v_proc := v_procs(f_ri(1, v_procs.COUNT));
        v_qt   := f_ri(1, 5);
        INSERT INTO aih_calc_vlr
        VALUES (v_h, 
            v_ano_ep, 
            v_nr, 
            v_proc, 
            v_qt,
            ROUND(DBMS_RANDOM.VALUE(50, 800), 2), 
            ROUND(DBMS_RANDOM.VALUE(100, 3000), 2),
            ROUND(DBMS_RANDOM.VALUE(0, 400), 2));
      END LOOP;
    ELSE
      conta('cta_faturada_int', 
      v_h, 
      v_ano_ep, 
      v_nr, 
      p_data, 
      v_int_desc, 
      v_int_preco);
    IF f_r < 0.20 THEN
        conta('cta_paciente_int', 
            v_h, 
            v_ano_ep, 
            v_nr, 
            p_data, 
            v_int_desc, 
            v_int_preco);
      END IF;
    END IF;
  END LOOP;
  -- APAC reports (oncology) and their monthly billing
  FOR i IN 1 .. f_ri(2, 5) LOOP
    v_h := f_hospital;  
    v_pac := f_paciente;
    v_proc := v_onco(f_ri(1, v_onco.COUNT));
    v_cid  := CASE WHEN f_r < 0.5 
                   THEN 'C509' 
                   ELSE 'C61' 
                END;
    v_qt   := f_ri(1, 4);
    SELECT NVL(MAX(nr_laudo_apac), 0) + 1 
    INTO v_nr
    FROM laudo_apac 
    WHERE cd_hospital = v_h 
    AND dt_ano_laudo_apac = v_ano;
    INSERT INTO laudo_apac 
    VALUES (v_h, 
        v_ano, 
        v_nr, 
        NULL, 
        NULL, 
        v_pac, 
        v_proc, 
        v_cid, 
        p_data);
    INSERT INTO laudo_pac_cobr_servico 
    VALUES (v_h, 
        v_ano, 
        v_nr, 
        TRUNC(p_data, 'MM'), 
        v_qt, 
        p_data);
  END LOOP;
  IF EXTRACT(DAY FROM p_data) = 1 
    THEN -- half the reports bill another month
    INSERT INTO laudo_pac_cobr_servico
    SELECT cd_hospital, 
        dt_ano_laudo_apac, 
        nr_laudo_apac, 
        TRUNC(p_data, 'MM'),
        TRUNC(DBMS_RANDOM.VALUE(1, 5)), 
        p_data
    FROM laudo_pac_cobr_servico
    WHERE dt_competencia = ADD_MONTHS(TRUNC(p_data, 'MM'), -1)
       AND DBMS_RANDOM.VALUE < 0.5;
  END IF;
END prc_gerar_dia;
/

--SHOW ERRORS PROCEDURE prc_gerar_dia

-- Simulates every day from the clock up to p_ate (inclusive), one commit per day.
-- First run: the clock starts at the last visit day written by seed.py.
CREATE OR REPLACE PROCEDURE prc_simular_ate (p_ate IN DATE) AS
  v_dia DATE;
BEGIN
  BEGIN
    SELECT dt_simulada 
    INTO v_dia 
    FROM sim_relogio 
    WHERE id = 1;
  EXCEPTION WHEN NO_DATA_FOUND 
            THEN SELECT TRUNC(
                    MAX(dt_atendimento)) 
                    INTO v_dia 
                    FROM baa;
    INSERT INTO sim_relogio (id, dt_simulada) 
    VALUES (1, v_dia);
    COMMIT;
  END;
  WHILE v_dia < TRUNC(p_ate) LOOP
    v_dia := v_dia + 1;
    prc_gerar_dia(v_dia);
    IF EXTRACT(DAY FROM v_dia) = 1 
        THEN prc_reajustar_precos(v_dia);
    END IF;
    prc_avancar_status(v_dia);                              -- commits
    UPDATE sim_relogio 
    SET dt_simulada = v_dia 
    WHERE id = 1;
    COMMIT;
  END LOOP;
END prc_simular_ate;
/

--SHOW ERRORS PROCEDURE prc_simular_ate