"""Seed the on-prem Oracle source with synthetic hospital billing history and known defects.

Usage:
    uv run python onprem/generator/seed.py              # full volumes (Phase 2 targets)
    uv run python onprem/generator/seed.py --scale 0.05 # 5% of the volumes, for quick runs

Clean rows are generated first; inject_defects() then breaks them at the rates in RATES,
so docs/data-issues.md can quote exactly what was broken. Re-running deletes and reloads
every table, and the fixed seed gives the same data for the same end date.
"""
import argparse
import os
from datetime import date, timedelta

import numpy as np
import pandas as pd
from faker import Faker

SEED = 42
START = date(2024, 6, 1)

VOLUMES = {"paciente": 25_000, "baa": 60_000, "fia": 12_000, "apac": 3_000}
SHARE_SUS = {"baa": 0.30, "fia": 0.65}       # rest are private plans
SHARE_PATIENT_ACCOUNT = 0.20                 # episodes that also get a cta_paciente_* account

# Defect rates, one per row of the Phase 2 catalog (numbers = catalog #)
RATES = {
    "1_discount_items": 0.04,       # share of item lines that are discounts, spelled 4 ways
    "2_double_posted": 0.02,
    "3_zero_value": 0.03,
    "4_qty_x100": 0.005,
    "5_duplicate_patient": 0.01,
    "6_cpf_digits_only": 0.30, "6_cpf_null": 0.05, "6_messy_name": 0.05,
    "7_birth_null": 0.02, "7_birth_1900": 0.01, "7_birth_future": 0.003,
    "9_cid_messy": 0.10,
    "10_orphan_items": 0.005, "10_unknown_patient": 0.003,
    "11_status_off_domain": 0.015,
    "12_launch_before_attendance": 0.01, "12_sentinel_date": 0.002,
    "13_price_same_date": 0.01, "13_no_price": 0.02,
    "14_two_plans": 0.02,
    "bpa_unit_null": 0.10,
}

HOSPITALS = [(1, "HOSPITAL SANTA AURORA"), (2, "HOSPITAL VERTICE NORTE"), (3, "POLICLINICA ORION")]
HOSPITAL_WEIGHTS = [0.5, 0.3, 0.2]
PLANS = [  # (code, name, type); 101-103 are the same plan under 3 spellings (defect 8)
    (1, "SUS", "SUS"),
    (101, "UNIMED", "CONVENIO"), (102, "Unimed ", "CONVENIO"), (103, "UNIMED MANAUS", "CONVENIO"),
    (104, "VIDA PLENA SAUDE", "CONVENIO"), (105, "NORTE MED", "CONVENIO"), (106, "CUIDAR MAIS", "CONVENIO"),
    (107, "AMAZONIA SAUDE", "CONVENIO"), (108, "RIO NEGRO ASSISTENCIA", "CONVENIO"),
    (109, "SERVIDOR PUBLICO SAUDE", "CONVENIO"), (110, "PREVIDA", "CONVENIO"), (111, "BEM ESTAR PLANOS", "CONVENIO"),
    (112, "ALIANCA MEDICA", "CONVENIO"), (113, "SAUDE INTEGRAL", "CONVENIO"), (900, "PARTICULAR", "PARTIC"),
]
CIDS = [  # common hospital CID-10 codes (public classification)
    ("J189", "Pneumonia não especificada"), ("I10", "Hipertensão essencial"),
    ("E119", "Diabetes mellitus tipo 2 sem complicações"), ("N390", "Infecção do trato urinário"),
    ("K359", "Apendicite aguda não especificada"), ("O800", "Parto espontâneo cefálico"),
    ("O821", "Parto por cesariana de emergência"), ("I219", "Infarto agudo do miocárdio"),
    ("I64", "Acidente vascular cerebral não especificado"), ("J449", "Doença pulmonar obstrutiva crônica"),
    ("A099", "Gastroenterite e colite de origem infecciosa"), ("K802", "Calculose da vesícula biliar"),
    ("S720", "Fratura do colo do fêmur"), ("S525", "Fratura da extremidade distal do rádio"),
    ("R509", "Febre não especificada"), ("R104", "Dor abdominal"), ("J069", "Infecção aguda das vias aéreas superiores"),
    ("A90", "Dengue clássica"), ("B342", "Infecção por coronavírus"), ("I500", "Insuficiência cardíaca congestiva"),
    ("N179", "Insuficiência renal aguda"), ("C509", "Neoplasia maligna da mama"), ("C61", "Neoplasia maligna da próstata"),
    ("Z000", "Exame médico geral"), ("Z349", "Supervisão de gravidez normal"), ("M545", "Dor lombar baixa"),
    ("K297", "Gastrite não especificada"), ("L039", "Celulite não especificada"), ("T784", "Alergia não especificada"),
    ("F329", "Episódio depressivo não especificado"),
]
PROCEDURE_GROUPS = [  # (code prefix, base name) for proced_sia
    ("0301", "CONSULTA MEDICA ESPECIALIZADA"), ("0202", "EXAME LABORATORIAL"), ("0204", "RADIOLOGIA"),
    ("0205", "ULTRASSONOGRAFIA"), ("0206", "TOMOGRAFIA"), ("0303", "TRATAMENTO CLINICO"),
    ("0407", "CIRURGIA DO APARELHO DIGESTIVO"), ("0408", "CIRURGIA ORTOPEDICA"), ("0411", "CIRURGIA OBSTETRICA"),
    ("0304", "TRATAMENTO EM ONCOLOGIA"),
]
ITEMS = [  # (description, unit price BRL, max quantity, inpatient only)
    ("DIARIA ENFERMARIA", 450.0, 10, True), ("DIARIA UTI ADULTO", 1800.0, 7, True),
    ("TAXA DE SALA CIRURGICA", 900.0, 1, True), ("CONSULTA EMERGENCIA", 180.0, 1, False),
    ("SORO FISIOLOGICO 0,9% 500ML", 8.5, 6, False), ("DIPIRONA 500MG/ML AMPOLA", 3.2, 6, False),
    ("CEFTRIAXONA 1G", 28.0, 8, False), ("OMEPRAZOL 40MG", 12.0, 6, False),
    ("LUVA DE PROCEDIMENTO", 0.9, 40, False), ("SERINGA 10ML", 1.1, 20, False),
    ("EQUIPO MACROGOTAS", 6.4, 4, False), ("CATETER INTRAVENOSO 20G", 7.8, 3, False),
    ("HEMOGRAMA COMPLETO", 25.0, 2, False), ("PROTEINA C REATIVA", 32.0, 2, False),
    ("RAIO-X DE TORAX", 95.0, 1, False), ("TOMOGRAFIA DE CRANIO", 520.0, 1, False),
    ("ULTRASSOM ABDOMINAL", 230.0, 1, False), ("ELETROCARDIOGRAMA", 60.0, 1, False),
    ("CURATIVO SIMPLES", 35.0, 3, False), ("OXIGENIO POR HORA", 15.0, 24, True),
]
DISCOUNT_SPELLINGS = ["Desconto", "DESCONTO", " desconto ", "Desc."]


def _dates(rng, n, start, end):
    days = (end - start).days
    return pd.to_datetime(start) + pd.to_timedelta(rng.integers(0, days + 1, n), unit="D") \
        + pd.to_timedelta(rng.integers(7 * 60, 22 * 60, n), unit="m")


def _status_by_age(rng, age_days):
    """Account status that a real billing cycle would show for an account of this age."""
    age = np.asarray(age_days)
    r = rng.random(len(age))
    return np.select(
        [age < 3, age < 10, age < 30, age < 60],
        [np.full(len(age), "ABE"),
         np.where(r < 0.3, "ABE", "FAT"),
         np.where(r < 0.3, "FAT", np.where(r < 0.9, "ENC", "BLO")),
         np.where(r < 0.4, "ENC", np.where(r < 0.95, "PAG", "BLO"))],
        np.where(r < 0.9, "PAG", np.where(r < 0.97, "ENC", "BLO")))


def _numbered(df, keys, col):
    """Sequential number per key group, e.g. nr_baa restarts per hospital and year."""
    df[col] = df.groupby(keys).cumcount() + 1
    return df


def generate(scale=1.0, end=None, seed=SEED):
    """Return {table: DataFrame} of clean rows; call inject_defects() on each afterwards."""
    end = end or date.today() - timedelta(days=1)
    rng = np.random.default_rng(seed)
    fake = Faker("pt_BR")
    Faker.seed(seed)
    n = {k: max(10, int(v * scale)) for k, v in VOLUMES.items()}
    t = {}

    t["hospital"] = pd.DataFrame(HOSPITALS, columns=["cd_hospital", "ds_hospital"])
    t["plano_saude"] = pd.DataFrame(PLANS, columns=["cd_plano_saude", "ds_plano_saude", "tp_plano"])
    t["cid10"] = pd.DataFrame(CIDS, columns=["cd_cid", "ds_cid"])

    procs = [(int(f"{p}{i:06d}"), f"{name} {i:03d}") for p, name in PROCEDURE_GROUPS for i in range(1, 41)]
    t["proced_sia"] = pd.DataFrame(procs, columns=["cd_proced_sia", "ds_proced_sia"])
    np_ = len(procs)
    base = pd.DataFrame({"cd_proced_sia": [p[0] for p in procs],
                         "dt_vig_proced_sia": pd.Timestamp("2024-01-01"),
                         "vl_serv_prof": rng.uniform(5, 500, np_).round(2),
                         "vl_outros": rng.uniform(0, 100, np_).round(2)})
    bump = base.sample(frac=0.30, random_state=seed).assign(dt_vig_proced_sia=pd.Timestamp("2025-06-01"))
    bump[["vl_serv_prof", "vl_outros"]] = (bump[["vl_serv_prof", "vl_outros"]] * 1.08).round(2)
    t["proced_sia_vigencia"] = pd.concat([base, bump], ignore_index=True)

    pac = pd.DataFrame({"cd_paciente": np.arange(1, n["paciente"] + 1)})
    pac["nm_paciente"] = [fake.name().upper() for _ in range(len(pac))]
    pac["dt_nascimento"] = pd.to_datetime(date(1935, 1, 1)) + pd.to_timedelta(rng.integers(0, 90 * 365, len(pac)), unit="D")
    pac["tp_sexo"] = rng.choice(["F", "M"], len(pac))
    pac["nr_cpf"] = [fake.cpf() for _ in range(len(pac))]
    pac["nr_cns"] = [f"{x:015d}" for x in rng.integers(10**14, 10**15, len(pac))]
    pac["dt_atualizacao"] = _dates(rng, len(pac), START - timedelta(days=365), end)
    t["paciente"] = pac

    private = [p[0] for p in PLANS if p[2] != "SUS"]

    def episodes(kind, count):
        df = pd.DataFrame({"cd_hospital": rng.choice([h[0] for h in HOSPITALS], count, p=HOSPITAL_WEIGHTS)})
        df["dt"] = _dates(rng, count, START, end)
        df["cd_paciente"] = rng.integers(1, n["paciente"] + 1, count)
        df["cd_cid"] = rng.choice([c[0] for c in CIDS], count)
        sus = rng.random(count) < SHARE_SUS[kind]
        df["cd_plano_saude"] = np.where(sus, 1, rng.choice(private, count))
        df = df.sort_values("dt", ignore_index=True)
        df["ano"] = df.dt.dt.year
        return _numbered(df, ["cd_hospital", "ano"], "nr")

    b = episodes("baa", n["baa"])
    t["baa"] = pd.DataFrame({"cd_hospital": b.cd_hospital, "dt_ano_baa": b.ano, "nr_baa": b.nr,
                             "cd_paciente": b.cd_paciente, "cd_plano_saude": b.cd_plano_saude,
                             "cd_cid": b.cd_cid, "dt_atendimento": b.dt, "dt_atualizacao": b.dt})
    f = episodes("fia", n["fia"])
    f["baixa"] = f.dt + pd.to_timedelta(rng.integers(1, 16, len(f)), unit="D")
    t["fia"] = pd.DataFrame({"cd_hospital": f.cd_hospital, "dt_ano_fia": f.ano, "nr_fia": f.nr,
                             "cd_paciente": f.cd_paciente, "cd_cid": f.cd_cid, "dt_internacao": f.dt,
                             "dt_baixa": f.baixa, "dt_atualizacao": f.baixa})
    t["fia_tipo_plano"] = pd.DataFrame({"cd_hospital": f.cd_hospital, "dt_ano_fia": f.ano, "nr_fia": f.nr,
                                        "cd_plano_saude": f.cd_plano_saude, "dt_atualizacao": f.dt})

    # Private-plan accounts: every private episode gets a "faturada" account, 20% also a "paciente" one
    items_catalog = pd.DataFrame(ITEMS, columns=["desc", "price", "max_qty", "inpatient"])

    def accounts(ep, kind, ref_cols, ep_date):
        priv = ep[ep.cd_plano_saude != 1]
        out = {}
        for tipo, mask in (("faturada", np.ones(len(priv), bool)),
                           ("paciente", rng.random(len(priv)) < SHARE_PATIENT_ACCOUNT)):
            e = priv[mask].reset_index(drop=True)
            name = f"cta_{tipo}_{kind}"
            key = f"nr_{name}"
            age = (pd.Timestamp(end) - e[ep_date]).dt.days
            hdr = pd.DataFrame({key: np.arange(1, len(e) + 1)})
            for src, dst in ref_cols.items():
                hdr[dst] = e[src].values
            hdr["cd_sit_conta"] = _status_by_age(rng, age)
            hdr["dt_atualizacao"] = e[ep_date] + pd.to_timedelta(np.minimum(age, 45) // 2, unit="D")
            k = rng.integers(3, 16, len(e))                     # items per account
            it = pd.DataFrame({key: np.repeat(hdr[key].values, k),
                               "base_dt": np.repeat(e[ep_date].values, k)})
            pool = items_catalog if kind == "int" else items_catalog[~items_catalog.inpatient]
            pick = pool.iloc[rng.integers(0, len(pool), len(it))].reset_index(drop=True)
            it["nr_item"] = it.groupby(key).cumcount() + 1
            it["dt_lancamento"] = pd.to_datetime(it.base_dt).dt.normalize() + pd.to_timedelta(rng.integers(0, 6, len(it)), unit="D")
            it["ds_lancamento"] = pick["desc"].values
            it["qt_lancamento"] = rng.integers(1, pick.max_qty.values + 1).astype(float)
            it["vl_lancamento"] = (it.qt_lancamento * pick.price.values).round(2)
            it["dt_atualizacao"] = it.dt_lancamento
            out[name] = hdr
            out[f"{name}_item"] = it.drop(columns="base_dt")
        return out

    t.update(accounts(t["baa"], "ext", {"cd_hospital": "baa_cd_hospital", "dt_ano_baa": "dt_ano_baa",
                                        "nr_baa": "nr_baa"}, "dt_atendimento"))
    fia_plan = t["fia"].assign(cd_plano_saude=t["fia_tipo_plano"].cd_plano_saude.values)
    t.update(accounts(fia_plan, "int", {"cd_hospital": "fia_cd_hospital", "dt_ano_fia": "dt_ano_fia",
                                        "nr_fia": "nr_fia"}, "dt_baixa"))

    # SUS: BPA lines for SUS outpatient visits, AIH for SUS admissions, APAC reports
    price = t["proced_sia_vigencia"].sort_values("dt_vig_proced_sia").groupby("cd_proced_sia").last()
    proc_ids = t["proced_sia"].cd_proced_sia.values

    sb = t["baa"][t["baa"].cd_plano_saude == 1].reset_index(drop=True)
    k = rng.integers(1, 7, len(sb))
    bpa = sb.loc[np.repeat(sb.index, k)].reset_index(drop=True)
    bpa_proc = rng.choice(proc_ids, len(bpa))
    age = (pd.Timestamp(end) - bpa.dt_atendimento).dt.days.values
    t["tu_bpa_unificada"] = pd.DataFrame({
        "nr_seq_bpa": np.arange(1, len(bpa) + 1), "cd_hospital": bpa.cd_hospital,
        "baa_cd_hospital": bpa.cd_hospital, "dt_ano_baa": bpa.dt_ano_baa, "nr_baa": bpa.nr_baa,
        "cd_proced_sia": bpa_proc, "cd_cid": bpa.cd_cid, "dt_atend": bpa.dt_atendimento.dt.normalize(),
        "qt_proced_sia": rng.integers(1, 4, len(bpa)),
        "vl_unit_proced": (price.vl_serv_prof + price.vl_outros).reindex(bpa_proc).values.round(2),
        "id_situacao": np.where(age > 30, "L", rng.choice(["O", "D", "N"], len(bpa))),
        "dt_atualizacao": bpa.dt_atendimento})

    sf = t["fia"][t["fia_tipo_plano"].cd_plano_saude.values == 1].reset_index(drop=True)
    age = (pd.Timestamp(end) - sf.dt_baixa).dt.days.values
    r = rng.random(len(sf))
    t["aih"] = pd.DataFrame({
        "cd_hospital": sf.cd_hospital, "dt_ano_fia": sf.dt_ano_fia, "nr_fia": sf.nr_fia,
        "nr_aih": [f"{x:013d}" for x in rng.integers(10**12, 10**13, len(sf))], "cd_cid": sf.cd_cid,
        "dt_entrada_sus": sf.dt_internacao, "dt_emissao": sf.dt_baixa + pd.to_timedelta(rng.integers(1, 11, len(sf)), unit="D"),
        "id_situacao_aih": np.where(age > 30, np.where(r < 0.93, "L", "B"), rng.choice(list("AORFNC"), len(sf))),
        "dt_atualizacao": sf.dt_baixa})
    k = rng.integers(1, 4, len(sf))
    calc = sf.loc[np.repeat(sf.index, k)].reset_index(drop=True)
    t["aih_calc_vlr"] = pd.DataFrame({
        "cd_hospital": calc.cd_hospital, "dt_ano_fia": calc.dt_ano_fia, "nr_fia": calc.nr_fia,
        "cd_ssm": rng.choice(proc_ids, len(calc)), "qt_ato_prof": rng.integers(1, 6, len(calc)),
        "vl_sp_calc": rng.uniform(50, 800, len(calc)).round(2), "vl_sh_calc": rng.uniform(100, 3000, len(calc)).round(2),
        "vl_an_calc": rng.uniform(0, 400, len(calc)).round(2)})

    na = n["apac"]
    ap = pd.DataFrame({"cd_hospital": rng.choice([h[0] for h in HOSPITALS], na, p=HOSPITAL_WEIGHTS),
                       "dt": _dates(rng, na, START, end)}).sort_values("dt", ignore_index=True)
    ap["dt_ano_laudo_apac"] = ap.dt.dt.year
    ap = _numbered(ap, ["cd_hospital", "dt_ano_laudo_apac"], "nr_laudo_apac")
    onco = t["proced_sia"][t["proced_sia"].cd_proced_sia.astype(str).str.startswith("304")].cd_proced_sia.values
    t["laudo_apac"] = pd.DataFrame({
        "cd_hospital": ap.cd_hospital, "dt_ano_laudo_apac": ap.dt_ano_laudo_apac, "nr_laudo_apac": ap.nr_laudo_apac,
        "dt_ano_fia": pd.array([None] * na, dtype="Int64"), "nr_fia": pd.array([None] * na, dtype="Int64"),
        "cd_paciente": rng.integers(1, n["paciente"] + 1, na), "cd_proced_sia": rng.choice(onco, na),
        "cd_cid": rng.choice(["C509", "C61"], na), "dt_atualizacao": ap.dt})
    k = rng.integers(1, 4, na)
    cob = ap.loc[np.repeat(ap.index, k)].reset_index(drop=True)
    cob["m"] = cob.groupby(["cd_hospital", "dt_ano_laudo_apac", "nr_laudo_apac"]).cumcount()
    comp = pd.to_datetime([d + pd.DateOffset(months=int(m)) for d, m in zip(cob.dt.dt.to_period("M").dt.to_timestamp(), cob.m)])
    keep = comp <= pd.Timestamp(end)
    t["laudo_pac_cobr_servico"] = pd.DataFrame({
        "cd_hospital": cob.cd_hospital, "dt_ano_laudo_apac": cob.dt_ano_laudo_apac,
        "nr_laudo_apac": cob.nr_laudo_apac, "dt_competencia": comp,
        "qt_proced_sia_realizado": rng.integers(1, 5, len(cob)), "dt_atualizacao": comp})[keep].reset_index(drop=True)
    return t


def inject_defects(t, seed=SEED):
    """Break the clean tables at the rates in RATES (in place) and return them."""
    rng = np.random.default_rng(seed + 1)
    pick = lambda df, rate: rng.random(len(df)) < rate

    p = t["paciente"]
    dup = p[pick(p, RATES["5_duplicate_patient"])].copy()
    dup["cd_paciente"] = np.arange(p.cd_paciente.max() + 1, p.cd_paciente.max() + 1 + len(dup))
    dup["nm_paciente"] = dup.nm_paciente.str.title()
    p = pd.concat([p, dup], ignore_index=True)
    m = pick(p, RATES["6_messy_name"])
    p.loc[m, "nm_paciente"] = "  " + p.loc[m, "nm_paciente"].str.lower().str.replace(" ", "   ") + " "
    m = pick(p, RATES["6_cpf_digits_only"])
    p.loc[m, "nr_cpf"] = p.loc[m, "nr_cpf"].str.replace(r"\D", "", regex=True)
    p.loc[pick(p, RATES["6_cpf_null"]), "nr_cpf"] = None
    r = rng.random(len(p))
    p.loc[r < RATES["7_birth_null"], "dt_nascimento"] = pd.NaT
    p.loc[(r >= 0.5) & (r < 0.5 + RATES["7_birth_1900"]), "dt_nascimento"] = pd.Timestamp("1900-01-01")
    p.loc[(r >= 0.9) & (r < 0.9 + RATES["7_birth_future"]), "dt_nascimento"] = pd.Timestamp("2030-01-01")
    t["paciente"] = p

    def messy_cid(s):
        return s[:3] + rng.choice([".", " ", ""]) + s[3:] if len(s) > 3 else s.lower()
    for name in ("baa", "fia", "aih", "tu_bpa_unificada", "laudo_apac"):
        df = t[name]
        m = pick(df, RATES["9_cid_messy"])
        df.loc[m, "cd_cid"] = [messy_cid(c).lower() if rng.random() < 0.5 else messy_cid(c) for c in df.loc[m, "cd_cid"]]
    for name in ("baa", "fia"):
        df = t[name]
        df.loc[pick(df, RATES["10_unknown_patient"]), "cd_paciente"] = 9_000_000 + rng.integers(1, 9999)

    for name in ("cta_faturada_ext", "cta_paciente_ext", "cta_faturada_int", "cta_paciente_int"):
        h, it = t[name], t[f"{name}_item"]
        key = f"nr_{name}"
        h.loc[pick(h, RATES["11_status_off_domain"]), "cd_sit_conta"] = rng.choice(["Pag", "PG", None])

        disc = it[pick(it, RATES["1_discount_items"])].copy()             # a discount line on those accounts
        disc["ds_lancamento"] = rng.choice(DISCOUNT_SPELLINGS, len(disc))
        disc["qt_lancamento"] = 1.0
        disc["vl_lancamento"] = (disc.vl_lancamento * 0.1).round(2) + 1   # positive: the source keeps the sign in the text
        dbl = it[pick(it, RATES["2_double_posted"])].copy()                # same line posted twice
        it = pd.concat([it, disc, dbl], ignore_index=True)
        it["nr_item"] = it.groupby(key).cumcount() + 1                     # new nr_item for the added lines

        m = pick(it, RATES["3_zero_value"])
        it.loc[m, "vl_lancamento"] = np.where(rng.random(m.sum()) < 0.5, 0.0, it.loc[m, "vl_lancamento"])
        it.loc[m & (it.vl_lancamento != 0), "qt_lancamento"] = 0.0
        it.loc[pick(it, RATES["4_qty_x100"]), "qt_lancamento"] *= 100
        m = pick(it, RATES["12_launch_before_attendance"])
        it.loc[m, "dt_lancamento"] -= pd.to_timedelta(rng.integers(3, 11, m.sum()), unit="D")
        m = pick(it, RATES["12_sentinel_date"])
        it.loc[m, "dt_lancamento"] = rng.choice([pd.Timestamp("1900-01-01"), pd.Timestamp("2099-12-31")], m.sum())
        m = pick(it, RATES["10_orphan_items"])
        it.loc[m, key] = it[key].max() + 1 + np.arange(m.sum())
        t[f"{name}_item"] = it

    v = t["proced_sia_vigencia"]
    same = v[pick(v, RATES["13_price_same_date"])]
    no_price = set(rng.choice(t["proced_sia"].cd_proced_sia, int(len(t["proced_sia"]) * RATES["13_no_price"]), replace=False))
    t["proced_sia_vigencia"] = pd.concat([v, same], ignore_index=True).query("cd_proced_sia not in @no_price")

    ftp = t["fia_tipo_plano"]
    extra = ftp[pick(ftp, RATES["14_two_plans"])].copy()
    extra["cd_plano_saude"] = rng.choice([p[0] for p in PLANS if p[0] != 1], len(extra))
    extra["dt_atualizacao"] = extra.dt_atualizacao + pd.Timedelta(days=1)
    t["fia_tipo_plano"] = pd.concat([ftp, extra], ignore_index=True)

    bpa = t["tu_bpa_unificada"]
    bpa.loc[pick(bpa, RATES["bpa_unit_null"]), "vl_unit_proced"] = np.nan
    return t


LOAD_ORDER = ["hospital", "plano_saude", "cid10", "proced_sia", "proced_sia_vigencia", "paciente",
              "baa", "fia", "fia_tipo_plano",
              "cta_faturada_ext", "cta_faturada_ext_item", "cta_paciente_ext", "cta_paciente_ext_item",
              "cta_faturada_int", "cta_faturada_int_item", "cta_paciente_int", "cta_paciente_int_item",
              "aih", "aih_calc_vlr", "tu_bpa_unificada", "laudo_apac", "laudo_pac_cobr_servico"]


def load(conn, t, batch=10_000):
    """Delete and reload every table with named binds (works with oracledb and sqlite3)."""
    cur = conn.cursor()
    for name in reversed(LOAD_ORDER):
        cur.execute(f"DELETE FROM {name}")
    for name in LOAD_ORDER:
        df = t[name]
        cols = list(df.columns)
        sql = f"INSERT INTO {name} ({', '.join(cols)}) VALUES ({', '.join(':' + c for c in cols)})"
        conv = lambda x: (None if pd.isna(x) else x.to_pydatetime() if isinstance(x, pd.Timestamp)
                          else x.item() if hasattr(x, "item") else x)  # driver-native python types
        recs = [{c: conv(v) for c, v in zip(cols, row)} for row in df.itertuples(index=False)]
        for i in range(0, len(recs), batch):
            cur.executemany(sql, recs[i:i + batch])
        print(f"{name:26s} {len(df):>9,d} rows")
    conn.commit()


if __name__ == "__main__":
    import oracledb

    ap = argparse.ArgumentParser()
    ap.add_argument("--scale", type=float, default=1.0, help="fraction of the Phase 2 target volumes")
    args = ap.parse_args()
    tables = inject_defects(generate(args.scale))
    with oracledb.connect(user="healthcare", password=os.environ["APP_USER_PASSWORD"],
                          dsn="localhost:1521/FREEPDB1") as conn:
        load(conn, tables)
