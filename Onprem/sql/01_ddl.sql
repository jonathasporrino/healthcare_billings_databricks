-- Reference tables

create table hospital(
    cd_hospital     number(4)     primary key,
    ds_hospital     varchar(120)  not null,
    dt_atualizacao   DATE DEFAULT SYSDATE    
);

CREATE TABLE paciente (
  cd_paciente      NUMBER(10)     PRIMARY KEY,
  nm_paciente      VARCHAR2(150),
  dt_nascimento    DATE,
  tp_sexo          CHAR(1),
  nr_cpf           VARCHAR2(20),
  nr_cns           VARCHAR2(20),
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE plano_saude (
  cd_plano_saude   NUMBER(6)      PRIMARY KEY,
  ds_plano_saude   VARCHAR2(120),
  tp_plano         VARCHAR2(10),           -- SUS | CONVENIO | PARTIC
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE cid10 (
  cd_cid           VARCHAR2(6)    PRIMARY KEY,
  ds_cid           VARCHAR2(250)
);

CREATE TABLE proced_sia (
  cd_proced_sia    NUMBER(10)     PRIMARY KEY,
  ds_proced_sia    VARCHAR2(250)
);

-- no audit column on purpose: full extract every run
CREATE TABLE proced_sia_vigencia (
  cd_proced_sia     NUMBER(10)    NOT NULL,
  dt_vig_proced_sia DATE          NOT NULL,
  vl_serv_prof      NUMBER(12,2),
  vl_outros         NUMBER(12,2)
);

-- Outpatient (BAA) and inpatient (FIA) episodes
CREATE TABLE baa (
  cd_hospital      NUMBER(4)      NOT NULL,
  dt_ano_baa       NUMBER(4)      NOT NULL,
  nr_baa           NUMBER(10)     NOT NULL,
  cd_paciente      NUMBER(10),
  cd_plano_saude   NUMBER(6),
  cd_cid           VARCHAR2(10),
  dt_atendimento   DATE,
  dt_atualizacao   DATE DEFAULT SYSDATE,
  CONSTRAINT pk_baa PRIMARY KEY (cd_hospital, dt_ano_baa, nr_baa)
);

CREATE TABLE fia (
  cd_hospital      NUMBER(4)      NOT NULL,
  dt_ano_fia       NUMBER(4)      NOT NULL,
  nr_fia           NUMBER(10)     NOT NULL,
  cd_paciente      NUMBER(10),
  cd_cid           VARCHAR2(10),
  dt_internacao    DATE,
  dt_baixa         DATE,
  dt_atualizacao   DATE DEFAULT SYSDATE,
  CONSTRAINT pk_fia PRIMARY KEY (cd_hospital, dt_ano_fia, nr_fia)
);

CREATE TABLE fia_tipo_plano (
  cd_hospital      NUMBER(4)      NOT NULL,
  dt_ano_fia       NUMBER(4)      NOT NULL,
  nr_fia           NUMBER(10)     NOT NULL,
  cd_plano_saude   NUMBER(6)      NOT NULL,
  dt_atualizacao   DATE DEFAULT SYSDATE
);

-- Private-plan accounts: 4 header/item pairs with the same shape
CREATE TABLE cta_faturada_ext (
  nr_cta_faturada_ext NUMBER(12)  PRIMARY KEY,
  baa_cd_hospital  NUMBER(4),
  dt_ano_baa       NUMBER(4),
  nr_baa           NUMBER(10),
  cd_sit_conta     VARCHAR2(5),            -- ABE FAT ENC BLO PAG
  dt_atualizacao   DATE DEFAULT SYSDATE
);
CREATE TABLE cta_faturada_ext_item (
  nr_cta_faturada_ext NUMBER(12)  NOT NULL,
  nr_item          NUMBER(6)      NOT NULL,
  dt_lancamento    DATE,
  ds_lancamento    VARCHAR2(200),
  qt_lancamento    NUMBER(12,3),
  vl_lancamento    NUMBER(14,2),
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE cta_paciente_ext (
  nr_cta_paciente_ext NUMBER(12)  PRIMARY KEY,
  baa_cd_hospital  NUMBER(4),
  dt_ano_baa       NUMBER(4),
  nr_baa           NUMBER(10),
  cd_sit_conta     VARCHAR2(5),
  dt_atualizacao   DATE DEFAULT SYSDATE
);
CREATE TABLE cta_paciente_ext_item (
  nr_cta_paciente_ext NUMBER(12)  NOT NULL,
  nr_item          NUMBER(6)      NOT NULL,
  dt_lancamento    DATE,
  ds_lancamento    VARCHAR2(200),
  qt_lancamento    NUMBER(12,3),
  vl_lancamento    NUMBER(14,2),
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE cta_faturada_int (
  nr_cta_faturada_int NUMBER(12)  PRIMARY KEY,
  fia_cd_hospital  NUMBER(4),
  dt_ano_fia       NUMBER(4),
  nr_fia           NUMBER(10),
  cd_sit_conta     VARCHAR2(5),
  dt_atualizacao   DATE DEFAULT SYSDATE
);
CREATE TABLE cta_faturada_int_item (
  nr_cta_faturada_int NUMBER(12)  NOT NULL,
  nr_item          NUMBER(6)      NOT NULL,
  dt_lancamento    DATE,
  ds_lancamento    VARCHAR2(200),
  qt_lancamento    NUMBER(12,3),
  vl_lancamento    NUMBER(14,2),
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE cta_paciente_int (
  nr_cta_paciente_int NUMBER(12)  PRIMARY KEY,
  fia_cd_hospital  NUMBER(4),
  dt_ano_fia       NUMBER(4),
  nr_fia           NUMBER(10),
  cd_sit_conta     VARCHAR2(5),
  dt_atualizacao   DATE DEFAULT SYSDATE
);
CREATE TABLE cta_paciente_int_item (
  nr_cta_paciente_int NUMBER(12)  NOT NULL,
  nr_item          NUMBER(6)      NOT NULL,
  dt_lancamento    DATE,
  ds_lancamento    VARCHAR2(200),
  qt_lancamento    NUMBER(12,3),
  vl_lancamento    NUMBER(14,2),
  dt_atualizacao   DATE DEFAULT SYSDATE
);

-- SUS billing
CREATE TABLE aih (
  cd_hospital      NUMBER(4)      NOT NULL,
  dt_ano_fia       NUMBER(4)      NOT NULL,
  nr_fia           NUMBER(10)     NOT NULL,
  nr_aih           VARCHAR2(13),
  cd_cid           VARCHAR2(10),
  dt_entrada_sus   DATE,
  dt_emissao       DATE,
  id_situacao_aih  CHAR(1),                 -- L B A O R F N C
  dt_atualizacao   DATE DEFAULT SYSDATE
);

-- no audit column on purpose
CREATE TABLE aih_calc_vlr (
  cd_hospital      NUMBER(4)      NOT NULL,
  dt_ano_fia       NUMBER(4)      NOT NULL,
  nr_fia           NUMBER(10)     NOT NULL,
  cd_ssm           NUMBER(10),               -- SIA procedure code
  qt_ato_prof      NUMBER(6),
  vl_sp_calc       NUMBER(12,2),
  vl_sh_calc       NUMBER(12,2),
  vl_an_calc       NUMBER(12,2)
);

CREATE TABLE tu_bpa_unificada (
  nr_seq_bpa       NUMBER(12)     PRIMARY KEY,
  cd_hospital      NUMBER(4),
  baa_cd_hospital  NUMBER(4),
  dt_ano_baa       NUMBER(4),
  nr_baa           NUMBER(10),
  cd_proced_sia    NUMBER(10),
  cd_cid           VARCHAR2(10),
  dt_atend         DATE,
  qt_proced_sia    NUMBER(6),
  vl_unit_proced   NUMBER(12,2),
  id_situacao      CHAR(1),                 -- L O D N
  dt_atualizacao   DATE DEFAULT SYSDATE
);

CREATE TABLE laudo_apac (
  cd_hospital       NUMBER(4)     NOT NULL,
  dt_ano_laudo_apac NUMBER(4)     NOT NULL,
  nr_laudo_apac     NUMBER(10)    NOT NULL,
  dt_ano_fia        NUMBER(4),
  nr_fia            NUMBER(10),
  cd_paciente       NUMBER(10),
  cd_proced_sia     NUMBER(10),
  cd_cid            VARCHAR2(10),
  dt_atualizacao    DATE DEFAULT SYSDATE,
  CONSTRAINT pk_laudo_apac PRIMARY KEY (cd_hospital, dt_ano_laudo_apac, nr_laudo_apac)
);

CREATE TABLE laudo_pac_cobr_servico (
  cd_hospital       NUMBER(4)     NOT NULL,
  dt_ano_laudo_apac NUMBER(4)     NOT NULL,
  nr_laudo_apac     NUMBER(10)    NOT NULL,
  dt_competencia    DATE          NOT NULL,
  qt_proced_sia_realizado NUMBER(6),
  dt_atualizacao    DATE DEFAULT SYSDATE
);
-- Simulation clock: one row, the last day prc_simular_ate generated
CREATE TABLE sim_relogio (
  id           NUMBER(1)  PRIMARY KEY,
  dt_simulada  DATE       NOT NULL
);
