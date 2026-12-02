"""Executa as consultas da Seção 3 (sql/consulta*.sql) no DW e gera os gráficos.

Uso:  python graficos.py            (conexão definida em db.py)
Saída: graficos/*.png e resultados/*.csv
"""
import sys

sys.stdout.reconfigure(encoding="utf-8")

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.ticker as mtick
import numpy as np
import pandas as pd
from matplotlib.colors import LinearSegmentedColormap, to_hex, to_rgb

from db import ROOT, q, read_sql

OUT = ROOT / "graficos"
RES = ROOT / "resultados"
OUT.mkdir(exist_ok=True)
RES.mkdir(exist_ok=True)

DATA_CORTE = "12/05/2026"

# ---------------------------------------------------------------- estilo
# Cor institucional do SUS (Manual de identidade visual, 1.05 Cores padrão):
# Pantone 287C, RGB 0 91 170.
AZUL_SUS = "#005BAA"
# Cores complementares escolhidas para ficar na mesma faixa de luminosidade e
# saturação do azul SUS (OKLCH L 0.46-0.58, C 0.12-0.16) e maximizar a distância
# entre todos os pares sob protanopia, deuteranopia e tritanopia.
# Validação (todos os pares): ΔE CVD mínimo 8.9, ΔE normal mínimo 20.4, contraste >= 3:1.
SERIES = [AZUL_SUS, "#C5521C", "#1A9064", "#8B2979"]  # azul SUS, laranja, verde, vinho
TEXT, TEXT2, GRID, SURF, MUTED = "#191919", "#666666", "#e6e6e6", "#ffffff", "#c9c9c9"


def tinta(cor, fracao):
    """Mistura a cor com branco (fracao=1 -> cor pura), como as saturações previstas no manual."""
    return to_hex(1 - fracao * (1 - np.array(to_rgb(cor))))


# Sequencial: tintas do azul SUS (20% a 100%) e um tom mais escuro para o extremo
SEQ = LinearSegmentedColormap.from_list(
    "seq_sus", [tinta(AZUL_SUS, f) for f in (0.15, 0.35, 0.55, 0.75, 1.0)] + ["#00376a"])
SEQ.set_bad("#efefef")

plt.rcParams.update({
    "figure.facecolor": SURF, "axes.facecolor": SURF, "savefig.facecolor": SURF,
    "font.family": "DejaVu Sans", "font.size": 10, "text.color": TEXT,
    "axes.edgecolor": MUTED, "axes.labelcolor": TEXT2, "axes.titlesize": 12,
    "axes.titleweight": "bold", "axes.titlelocation": "left", "axes.titlepad": 10,
    "axes.spines.top": False, "axes.spines.right": False,
    "axes.grid": True, "axes.axisbelow": True, "grid.color": GRID, "grid.linewidth": 0.8,
    "xtick.color": TEXT2, "ytick.color": TEXT2, "xtick.labelsize": 9, "ytick.labelsize": 9,
    "legend.frameon": False, "legend.fontsize": 9, "lines.linewidth": 2,
})


def save(fig, name, note=None):
    if note:
        fig.text(0.01, -0.01, note, fontsize=8, color=TEXT2, ha="left", va="top")
    fig.savefig(OUT / name, dpi=150, bbox_inches="tight")
    plt.close(fig)
    print("  ->", OUT / name)


def hbar(ax, labels, values, color=SERIES[0], fmt="{:.0f}", xmax=None):
    y = np.arange(len(labels))
    ax.barh(y, values, height=0.6, color=color, edgecolor=SURF, linewidth=2)
    ax.set_yticks(y, labels)
    if not ax.yaxis_inverted():
        ax.invert_yaxis()
    ax.grid(axis="y", visible=False)
    vmax = xmax or max(values) * 1.15
    ax.set_xlim(0, vmax)
    for yi, v in zip(y, values):
        if pd.notna(v):
            ax.text(v + vmax * 0.01, yi, fmt.format(v), va="center", fontsize=8.5, color=TEXT)


def heatmap(ax, mat: pd.DataFrame, fmt="{:.0f}", vmin=None, vmax=None, cbar_label=""):
    data = mat.to_numpy(dtype=float)
    im = ax.imshow(np.ma.masked_invalid(data), cmap=SEQ, aspect="auto", vmin=vmin, vmax=vmax)
    ax.set_xticks(range(mat.shape[1]), mat.columns)
    ax.set_yticks(range(mat.shape[0]), mat.index)
    ax.grid(False)
    for s in ax.spines.values():
        s.set_visible(False)
    ax.set_xticks(np.arange(-.5, mat.shape[1]), minor=True)
    ax.set_yticks(np.arange(-.5, mat.shape[0]), minor=True)
    ax.grid(which="minor", color=SURF, linewidth=2)
    ax.tick_params(which="minor", length=0)
    ax.tick_params(length=0)
    for i in range(data.shape[0]):
        for j in range(data.shape[1]):
            v = data[i, j]
            txt = "—" if np.isnan(v) else fmt.format(v)
            r, g, b_ = (np.array(im.to_rgba(v)[:3]) if not np.isnan(v) else np.ones(3))
            dark = 0.2126 * r ** 2.2 + 0.7152 * g ** 2.2 + 0.0722 * b_ ** 2.2 < 0.18
            ax.text(j, i, txt, ha="center", va="center", fontsize=8,
                    color="#ffffff" if dark else TEXT)
    cb = plt.colorbar(im, ax=ax, fraction=0.035, pad=0.02)
    cb.outline.set_visible(False)
    cb.ax.tick_params(labelsize=8, colors=TEXT2)
    cb.set_label(cbar_label, color=TEXT2, fontsize=8)
    return im


def ordem_regiao(s):
    return sorted(s, key=lambda r: (not r.startswith("Região"), r))


# ================================================================ Consulta 1
def consulta1():
    print("Consulta 1 - drill-down região -> bairro")
    sql_reg, sql_bairro = read_sql("consulta1_drill_down.sql")
    df, b = q(sql_reg), q(sql_bairro)
    df.to_csv(RES / "consulta1_regiao.csv", index=False)
    b.to_csv(RES / "consulta1_bairro.csv", index=False)
    ano_ini, ano_fim = 2022, 2025

    reg = df[df.ano.isna()].copy()
    reg = reg.set_index("regiao").loc[ordem_regiao(reg.regiao)].reset_index()

    # 1a - nível região: quantidade e proporção (dois painéis, mesmo eixo de categorias)
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(11, 4.8), sharey=True)
    hbar(a1, reg.regiao, reg.qtd_acompanhamentos)
    a1.set_title("Acompanhamentos de pré-natal")
    a1.set_xlabel("gestações")
    hbar(a2, reg.regiao, reg.prop_alto_risco, color=SERIES[1], fmt="{:.1f}%", xmax=50)
    a2.set_title("Proporção de alto risco")
    a2.xaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
    fig.suptitle(f"Consulta 1 · Nível região ({ano_ini}–{ano_fim})", x=0.01, ha="left",
                 fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c1a_regioes.png",
         "Alto risco = gestações 'Alto risco' / gestações com risco informado. "
         "'Não mapeado' = bairro sem correspondência no Relatório Anual.")

    # 1b - evolução anual por região (heatmaps lado a lado)
    ra = df[df.ano.notna()].astype({"ano": int})
    ordem = ordem_regiao(ra.regiao.unique())
    qtd = ra.pivot(index="regiao", columns="ano", values="qtd_acompanhamentos").loc[ordem]
    prop = ra.pivot(index="regiao", columns="ano", values="prop_alto_risco").loc[ordem]
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(12, 5))
    heatmap(a1, qtd, cbar_label="gestações")
    a1.set_title("Acompanhamentos por ano")
    heatmap(a2, prop, fmt="{:.1f}", cbar_label="% alto risco")
    a2.set_title("% de alto risco por ano")
    fig.suptitle("Consulta 1 · Evolução anual por região", x=0.01, ha="left",
                 fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c1b_regioes_por_ano.png")

    # 1c - drill-down: bairros de cada região (small multiples)
    b = b[b.regiao.str.startswith("Região")]
    regs = ordem_regiao(b.regiao.unique())
    ncol = 3
    nrow = int(np.ceil(len(regs) / ncol))
    fig, axes = plt.subplots(nrow, ncol, figsize=(16, 4.3 * nrow))
    for ax, r in zip(axes.flat, regs):
        sub = b[b.regiao == r].nlargest(8, "qtd_acompanhamentos")
        sub = sub.sort_values("prop_alto_risco", ascending=False)
        rp = reg.set_index("regiao").loc[r, "prop_alto_risco"]
        labels = [(n if len(n) <= 30 else n[:29] + "…") + f"  (n={int(k)})"
                  for n, k in zip(sub.bairro, sub.qtd_acompanhamentos)]
        hbar(ax, labels, sub.prop_alto_risco.fillna(0), color=SERIES[1], fmt="{:.0f}%", xmax=75)
        ax.set_ylim(7.6, -0.6)  # mesma altura de barra em todos os painéis
        ax.axvline(rp, color=TEXT, linewidth=1, linestyle=(0, (3, 3)))
        ax.text(rp + 1, 7.3, f"região {rp:.0f}%", fontsize=8, color=TEXT2, ha="left")
        ax.set_title(r, fontsize=11)
        ax.xaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
        ax.tick_params(axis="y", labelsize=8)
    for ax in list(axes.flat)[len(regs):]:
        ax.set_visible(False)
    fig.suptitle(f"Consulta 1 · Drill-down: % de alto risco nos bairros ({ano_ini}–{ano_fim})",
                 x=0.01, ha="left", fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c1c_bairros.png",
         "Até 8 bairros com mais acompanhamentos por região. Linha tracejada = proporção da região.")


# ================================================================ Consulta 2
def consulta2():
    print("Consulta 2 - roll-up mês -> bimestre -> quadrimestre -> ano")
    df = q(read_sql("consulta2_roll_up.sql")[0])
    df.to_csv(RES / "consulta2.csv", index=False)
    cats = [("consultas_prenatal", "Consulta de pré-natal"), ("exames", "Exame"),
            ("saude_bucal", "Saúde bucal")]
    note = (f"Dados até {DATA_CORTE} (último mês e período de 2026 incompletos). "
            "Em 2021 as 'primeiras consultas' incluem gestações iniciadas em 2020, "
            "pois o E-SUS começa em jan/2021.")

    m = df[df.nivel == "mes"].copy()
    m["data"] = pd.to_datetime(dict(year=m.ano, month=m.mes, day=1))
    m = m[m.data < "2026-05-01"]  # maio/2026 só tem 12 dias

    # 2a - mês: categorias + primeiras consultas (painéis empilhados, eixos próprios)
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(12, 7.5), sharex=True,
                                 gridspec_kw=dict(height_ratios=[2, 1]))
    for i, (c, lab) in enumerate(cats):
        a1.plot(m.data, m[c], color=SERIES[i], label=lab)
        a1.text(m.data.iloc[-1] + pd.Timedelta(days=12), m[c].iloc[-1], lab,
                color=TEXT, fontsize=9, va="center")
    a1.set_title("Procedimentos realizados por categoria (mês)")
    a1.set_ylabel("procedimentos")
    a1.legend(loc="upper left", ncols=3)
    a1.set_ylim(bottom=0)
    a2.plot(m.data, m.primeiras_consultas, color=SERIES[3])
    a2.set_title("Primeiras consultas de pré-natal (novas gestantes no mês)")
    a2.set_ylabel("gestações")
    a2.set_ylim(bottom=0)
    a1.set_xlim(m.data.min(), m.data.max() + pd.Timedelta(days=150))
    fig.suptitle("Consulta 2 · Granularidade mensal", x=0.01, ha="left",
                 fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c2a_mensal.png", note)

    # 2b - roll-up: bimestre, quadrimestre e ano (barras empilhadas por categoria)
    niveis = [("bimestre", lambda r: f"{r.ano}\nB{int(r.bimestre)}"),
              ("quadrimestre", lambda r: f"{r.ano}\nQ{int(r.quadrimestre)}"),
              ("ano", lambda r: f"{r.ano}")]
    fig, axes = plt.subplots(3, 1, figsize=(13, 12))
    for ax, (nv, lab) in zip(axes, niveis):
        d = df[df.nivel == nv].sort_values(["ano", "quadrimestre", "bimestre"]).reset_index(drop=True)
        x = np.arange(len(d))
        base = np.zeros(len(d))
        for i, (c, nome) in enumerate(cats):
            ax.bar(x, d[c], bottom=base, width=0.7, color=SERIES[i], label=nome,
                   edgecolor=SURF, linewidth=1.5)
            base += d[c].to_numpy()
        ax.set_xticks(x, [lab(r) for r in d.itertuples()], fontsize=8 if nv == "bimestre" else 9)
        ax.grid(axis="x", visible=False)
        ax.set_title(f"Por {nv}")
        ax.set_ylabel("procedimentos")
        for xi, tot, pc in zip(x, base, d.primeiras_consultas):
            if nv != "bimestre":
                ax.text(xi, tot * 1.01, f"{int(tot):,}".replace(",", "."), ha="center",
                        va="bottom", fontsize=8)
        ax.set_ylim(0, base.max() * 1.12)
    axes[0].legend(loc="upper left", ncols=3)
    fig.suptitle("Consulta 2 · Roll-up da dimensão Data (bimestre → quadrimestre → ano)",
                 x=0.01, ha="left", fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c2b_rollup.png", note)

    # 2c - primeiras consultas por quadrimestre (período oficial de avaliação)
    d = df[df.nivel == "quadrimestre"].sort_values(["ano", "quadrimestre"])
    fig, ax = plt.subplots(figsize=(12, 4))
    x = np.arange(len(d))
    cores = [SERIES[3] if not (a == 2026 and qd == 2) else MUTED
             for a, qd in zip(d.ano, d.quadrimestre)]
    ax.bar(x, d.primeiras_consultas, width=0.6, color=cores)
    for xi, v in zip(x, d.primeiras_consultas):
        ax.text(xi, v + 8, str(int(v)), ha="center", fontsize=8.5)
    ax.set_xticks(x, [f"{a}\nQ{int(qd)}" for a, qd in zip(d.ano, d.quadrimestre)])
    ax.grid(axis="x", visible=False)
    ax.set_title("Consulta 2 · Novas gestantes (primeira consulta) por quadrimestre")
    ax.set_ylabel("gestações")
    save(fig, "c2c_primeiras_quadrimestre.png",
         f"2026 Q2 (cinza) contém dados só até {DATA_CORTE}.")


# ================================================================ Consulta 3
def consulta3():
    print("Consulta 3 - slice (ano) and dice (regiões de menor C3)")
    df = q(read_sql("consulta3_slice_dice.sql")[0])
    df.to_csv(RES / "consulta3.csv", index=False)
    regioes = df.regioes.iloc[0]
    faixas = df.faixaetaria.tolist()
    metricas = [("prop_alto_risco", "Alto risco"), ("prop_g", "BP G · testes 1º tri"),
                ("prop_h", "BP H · testes 3º tri"), ("prop_k", "BP K · saúde bucal")]

    fig, (a1, a2) = plt.subplots(1, 2, figsize=(13, 5), gridspec_kw=dict(width_ratios=[3, 1.1]))
    x = np.arange(len(metricas))
    w = 0.26
    for i, f in enumerate(faixas):
        vals = [df.loc[df.faixaetaria == f, c].iloc[0] for c, _ in metricas]
        n = int(df.loc[df.faixaetaria == f, "qtd_acompanhamentos"].iloc[0])
        bars = a1.bar(x + (i - 1) * w, vals, width=w - 0.03, color=SERIES[i], label=f"{f} (n={n})")
        for b, v in zip(bars, vals):
            a1.text(b.get_x() + b.get_width() / 2, v + 1, f"{v:.0f}", ha="center", fontsize=8)
    a1.set_xticks(x, [m for _, m in metricas])
    a1.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
    a1.set_ylim(0, 80)
    a1.grid(axis="x", visible=False)
    a1.legend(loc="upper left", ncols=3)
    a1.set_title("Percentual de gestações")

    a2.bar(range(len(faixas)), df.media_c3, color=SERIES[:len(faixas)], width=0.6)
    for i, v in enumerate(df.media_c3):
        a2.text(i, v + 0.5, f"{v:.1f}", ha="center", fontsize=9)
    a2.set_xticks(range(len(faixas)), [f.replace(" anos", "\nanos") for f in faixas])
    a2.set_ylim(0, 46)
    a2.set_ylabel("pontos (máx. 46)")
    a2.grid(axis="x", visible=False)
    a2.set_title("Pontuação C3 parcial média")
    fig.suptitle(f"Consulta 3 · Slice 2025 × dice {regioes} (menores C3 médios)",
                 x=0.01, ha="left", fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c3_faixa_etaria.png",
         "Regiões escolhidas pela própria consulta: as 3 de menor pontuação C3 parcial média em 2025.")


# ================================================================ Consulta 4
def consulta4():
    print("Consulta 4 - pivot")
    cubo = q(read_sql("consulta4_pivot.sql")[0])
    faixas = ["Até 19 anos", "20 a 34 anos", "35 anos ou mais"]
    # pivô: mesmas células, eixos trocados (equivalente aos \crosstabview do SQL)
    ma = cubo.pivot(index="linha_a", columns="faixaetaria", values="prop_nao_planejada")[faixas]
    mb = cubo.pivot(index="linha_b", columns="regiao", values="prop_nao_planejada")
    mb = mb.loc[sorted(mb.index, key=lambda s: (s.split(" · ")[0], faixas.index(s.split(" · ")[1])))]
    ma.to_csv(RES / "consulta4_visaoA.csv")
    mb.to_csv(RES / "consulta4_visaoB.csv")

    # Visão A: (região, escolaridade) x faixa etária
    fig, ax = plt.subplots(figsize=(8, 11.5))
    heatmap(ax, ma, vmin=0, vmax=100, cbar_label="% não planejadas")
    ax.xaxis.tick_top()
    for i in range(4, len(ma), 4):
        ax.axhline(i - 0.5, color=TEXT, linewidth=1)
    ax.set_title("Consulta 4 · Visão A: região × escolaridade (linhas) por faixa etária",
                 pad=28)
    save(fig, "c4a_pivot_regiao_escolaridade.png",
         "% de gravidezes não planejadas entre as com planejamento informado, 2022–2025. "
         "'—' = sem gestações na célula.")

    # Visão B (pivoteada): (escolaridade, faixa etária) x região
    fig, ax = plt.subplots(figsize=(12, 6))
    heatmap(ax, mb, vmin=0, vmax=100, cbar_label="% não planejadas")
    ax.xaxis.tick_top()
    for i in range(3, len(mb), 3):
        ax.axhline(i - 0.5, color=TEXT, linewidth=1)
    ax.set_title("Consulta 4 · Visão B (pivô): escolaridade × faixa etária (linhas) por região",
                 pad=28)
    save(fig, "c4b_pivot_escolaridade_faixa.png",
         "Mesmo cubo, filtros e medida da Visão A; só a orientação muda. "
         "Células com poucas gestações (ex.: Superior, Até 19 anos) são instáveis.")

    # Resumo marginal: proporção por faixa etária e por escolaridade (cubo agregado)
    piv = cubo.pivot_table(index="nivelensino", columns="faixaetaria",
                           values=["nao_planejadas", "informadas"], aggfunc="sum")
    prop = (100 * piv["nao_planejadas"] / piv["informadas"])[faixas].loc[["Fundamental", "Médio", "Superior", "Não informado"]]
    fig, ax = plt.subplots(figsize=(10, 4.5))
    x = np.arange(len(prop))
    w = 0.26
    for i, f in enumerate(faixas):
        bars = ax.bar(x + (i - 1) * w, prop[f], width=w - 0.03, color=SERIES[i], label=f)
        for bb, v in zip(bars, prop[f]):
            if pd.notna(v):
                ax.text(bb.get_x() + bb.get_width() / 2, v + 1, f"{v:.0f}", ha="center", fontsize=8)
    ax.set_xticks(x, prop.index)
    ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
    ax.set_ylim(0, 100)
    ax.grid(axis="x", visible=False)
    ax.legend(loc="upper right", ncols=3)
    ax.set_title("Consulta 4 · % de não planejadas por escolaridade e faixa etária (todas as regiões)")
    save(fig, "c4c_escolaridade_faixa.png")


# ================================================================ Consulta 5
def consulta5():
    print("Consulta 5 - drill-across")
    df = q(read_sql("consulta5_drill_across.sql")[0])
    df.to_csv(RES / "consulta5.csv", index=False)
    d = df[df.regiao.str.startswith("Região")].reset_index(drop=True)

    # 5a - cumprimento das BPs por região (heatmap)
    bps = {"prop_a": "A\n1ª consulta ≤12 sem", "prop_b": "B\n≥7 consultas",
           "prop_g": "G\ntestes 1º tri", "prop_h": "H\ntestes 3º tri", "prop_k": "K\nsaúde bucal"}
    mat = d.set_index("regiao")[list(bps)].rename(columns=bps)
    mat["C3 médio (0–46)"] = d.set_index("regiao").media_c3
    fig, ax = plt.subplots(figsize=(11, 5.5))
    heatmap(ax, mat.iloc[:, :5], vmin=0, vmax=100, cbar_label="% de gestações")
    ax.xaxis.tick_top()
    for i, v in enumerate(mat["C3 médio (0–46)"]):
        ax.text(5.0, i, f"C3 {v:.1f}", va="center", ha="left", fontsize=9, color=TEXT)
    ax.set_xlim(-0.5, 5.9)
    ax.set_title("Consulta 5 · Cumprimento das boas práticas por região (FatoAcompanhamento)", pad=40)
    save(fig, "c5a_boas_praticas_regiao.png")

    # 5b - drill-across: procedimentos/gestação × cumprimento (3 dispersões)
    pares = [("consultas_por_gestacao", "prop_b", "Consultas por gestação", "% cumpre B (≥7 consultas)"),
             ("exames_por_gestacao", "prop_g", "Exames por gestação", "% cumpre G (testes 1º tri)"),
             ("saude_bucal_por_gestacao", "prop_k", "Atend. saúde bucal por gestação", "% cumpre K")]
    fig, axes = plt.subplots(1, 3, figsize=(16, 5.2))
    for ax, (xc, yc, xl, yl) in zip(axes, pares):
        ax.scatter(d[xc], d[yc], s=np.sqrt(d.gestacoes) * 6, color=SERIES[0], alpha=0.85,
                   edgecolor=SURF, linewidth=2, zorder=3)
        for r in d.itertuples():
            ax.annotate(r.regiao.replace("Região ", "R"), (getattr(r, xc), getattr(r, yc)),
                        xytext=(7, 4), textcoords="offset points", fontsize=8.5, color=TEXT)
        k, c0 = np.polyfit(d[xc], d[yc], 1, w=np.sqrt(d.gestacoes))
        xs = np.linspace(d[xc].min(), d[xc].max(), 10)
        ax.plot(xs, k * xs + c0, color=TEXT2, linewidth=1, linestyle=(0, (3, 3)), zorder=2)
        corr = np.corrcoef(d[xc], d[yc])[0, 1]
        ax.set_title(f"correlação r = {corr:.2f}", fontsize=10, fontweight="normal", color=TEXT2)
        ax.set_xlabel(xl)
        ax.set_ylabel(yl)
        ax.yaxis.set_major_formatter(mtick.PercentFormatter(decimals=0))
    fig.suptitle("Consulta 5 · Drill-across: volume de procedimentos (FatoProcedimento) × cumprimento "
                 "(FatoAcompanhamento)", x=0.01, ha="left", fontsize=14, fontweight="bold")
    fig.tight_layout()
    save(fig, "c5b_drill_across_dispersao.png",
         "Um ponto por região; área proporcional ao nº de gestações; reta = ajuste ponderado.")

    # 5c - procPorGestacao por categoria e região
    cats = [("consultas_por_gestacao", "Consulta de pré-natal"), ("exames_por_gestacao", "Exame"),
            ("saude_bucal_por_gestacao", "Saúde bucal")]
    fig, ax = plt.subplots(figsize=(13, 4.8))
    x = np.arange(len(d))
    w = 0.27
    for i, (c, lab) in enumerate(cats):
        bars = ax.bar(x + (i - 1) * w, d[c], width=w - 0.03, color=SERIES[i], label=lab)
        for bb, v in zip(bars, d[c]):
            ax.text(bb.get_x() + bb.get_width() / 2, v + 0.08, f"{v:.1f}", ha="center", fontsize=7.5)
    ax.set_xticks(x, d.regiao)
    ax.grid(axis="x", visible=False)
    ax.set_ylabel("procedimentos por gestação")
    ax.legend(loc="upper left", ncols=3)
    ax.set_ylim(0, d[[c for c, _ in cats]].to_numpy().max() * 1.15)
    ax.set_title("Consulta 5 · procPorGestacao por categoria e região")
    save(fig, "c5c_proc_por_gestacao.png")


if __name__ == "__main__":
    consulta1()
    consulta2()
    consulta3()
    consulta4()
    consulta5()
