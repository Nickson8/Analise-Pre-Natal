"""Roda as consultas de sql/consultas/ no DW e gera os gráficos em data/graficos/.

Uso: uv run --group graficos python graficos.py [1 2 3 4 5 6]
Sem argumentos, gera todos. A conexão vem do .env (PG_*, DW_DB).
"""

import re
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.colors import LinearSegmentedColormap, to_rgb
from matplotlib.patches import FancyBboxPatch, PathPatch, Wedge
from matplotlib.path import Path as Caminho
from psycopg.rows import dict_row

from dw_prenatal import pg

RAIZ = Path(__file__).resolve().parent
SQL = RAIZ / "sql" / "consultas"
SAIDA = RAIZ / "data" / "graficos"
DPI = 300

# ------------------------------------------------------------------ estilo
# Paleta validada para daltonismo (todos os pares): ΔE mínimo 9,5; visão normal 17,9.
ROXO, ROSA, AMARELO, VERDE = "#4F46E5", "#F0526B", "#D99000", "#0EA5A0"
TINTA, TINTA2, FUNDO, TRILHO = "#1E1B3A", "#6B6887", "#FFFFFF", "#F0EFF8"
NEUTRO = "#B9B6D3"
FAIXAS = ["Até 19 anos", "20 a 34 anos", "35 anos ou mais"]
COR_FAIXA = dict(zip(FAIXAS, (ROSA, ROXO, VERDE)))


def rampa(nome, *cores):
    return LinearSegmentedColormap.from_list(nome, cores)


RAMPA_ROXA = rampa("roxa", "#EEEDFD", "#A5A0F3", ROXO, "#2A2394")
RAMPA_ROSA = rampa("rosa", "#FEECEF", "#F8A3B0", ROSA, "#9C1832")

plt.rcParams.update({
    "font.family": ["Noto Sans", "DejaVu Sans"], "font.size": 12,
    "text.color": TINTA, "axes.labelcolor": TINTA2, "xtick.color": TINTA2, "ytick.color": TINTA2,
    "figure.facecolor": FUNDO, "axes.facecolor": FUNDO,
    "axes.spines.top": False, "axes.spines.right": False,
    "axes.spines.left": False, "axes.spines.bottom": False,
    "xtick.major.size": 0, "ytick.major.size": 0, "legend.frameon": False,
    "axes.titlesize": 14, "axes.titleweight": "bold", "axes.titlelocation": "left",
    "figure.titlesize": 20, "figure.titleweight": "bold",
})


# ------------------------------------------------------------------ dados
def consultar(arquivo):
    """Resultado (lista de dicts) de cada SELECT do arquivo; pula os \\crosstabview do psql."""
    texto = (SQL / arquivo).read_text(encoding="utf-8")
    texto = re.sub(r"--[^\n]*", "", texto)
    # um SELECT terminado em \crosstabview é só outra orientação do mesmo cubo
    texto = re.sub(r"select[^;]*?\\crosstabview[^\n]*", "", texto, flags=re.I)
    resultados = []
    with pg.connect("dw", row_factory=dict_row) as con:
        for comando in filter(None, map(str.strip, texto.split(";"))):
            cur = con.execute(comando)
            if cur.description:
                resultados.append([
                    {k: float(v) if v.__class__.__name__ == "Decimal" else v for k, v in r.items()}
                    for r in cur.fetchall()
                ])
        con.rollback()
    return resultados


def milhar(v):
    return f"{v:,.0f}".replace(",", ".")


def dec(v, casas=1):
    return f"{v:.{casas}f}".replace(".", ",")


def so_regioes(linhas):
    return [r for r in linhas if r["regiao"].startswith("Região")]


# ------------------------------------------------------------------ desenho
def titulo(fig, texto):
    fig.suptitle(texto, x=0.02, ha="left")


def salvar(fig, nome):
    SAIDA.mkdir(parents=True, exist_ok=True)
    fig.savefig(SAIDA / nome, dpi=DPI, bbox_inches="tight", pad_inches=0.25)
    plt.close(fig)
    print("  ->", nome)


def barra(ax, x0, y0, w, h, cor, horizontal=False, raio=6, **kw):
    """Barra com a ponta arredondada (raio em pontos). Os limites do eixo já devem estar fixos."""
    if w <= 0 or h <= 0:
        return
    caixa = ax.get_position()
    larg, alt = ax.figure.get_size_inches() * 72
    rx = raio * abs(np.ptp(ax.get_xlim())) / (caixa.width * larg)
    ry = raio * abs(np.ptp(ax.get_ylim())) / (caixa.height * alt)
    rx, ry = (min(rx, w), min(ry, h / 2)) if horizontal else (min(rx, w / 2), min(ry, h))
    x1, y1 = x0 + w, y0 + h
    if horizontal:
        v = [(x0, y0), (x1 - rx, y0), (x1, y0), (x1, y0 + ry), (x1, y1 - ry), (x1, y1),
             (x1 - rx, y1), (x0, y1), (x0, y0)]
    else:
        v = [(x1, y0), (x1, y1 - ry), (x1, y1), (x1 - rx, y1), (x0 + rx, y1), (x0, y1),
             (x0, y1 - ry), (x0, y0), (x1, y0)]
    C = Caminho
    ax.add_patch(PathPatch(Caminho(v, [C.MOVETO, C.LINETO, C.CURVE3, C.CURVE3, C.LINETO,
                                       C.CURVE3, C.CURVE3, C.LINETO, C.CLOSEPOLY]),
                           facecolor=cor, linewidth=0, **kw))


def barras_h(ax, nomes, valores, cores, texto, maximo):
    """Barras horizontais sobre um trilho claro, com o valor na ponta."""
    ax.set_xlim(0, maximo * 1.2)
    ax.set_ylim(len(nomes) - 0.45, -0.55)
    for i, v in enumerate(valores):
        barra(ax, 0, i - 0.3, maximo, 0.6, TRILHO, horizontal=True)
        barra(ax, 0, i - 0.3, v, 0.6, cores[i], horizontal=True)
        ax.text(maximo * 1.02, i, texto(v), va="center", fontweight="bold")
    ax.set_yticks(range(len(nomes)), nomes)
    ax.tick_params(axis="y", labelcolor=TINTA)
    ax.set_xticks([])


def barras_grupo(ax, categorias, series, texto, maximo):
    """Barras verticais agrupadas. series = [(nome, cor, valores)]."""
    n = len(series)
    larg = 0.8 / n
    ax.set_xlim(-0.55, len(categorias) - 0.45)
    ax.set_ylim(0, maximo)
    for j, (_, cor, valores) in enumerate(series):
        for i, v in enumerate(valores):
            if v is None:
                continue
            x = i - 0.4 + j * larg
            barra(ax, x + 0.02, 0, larg - 0.04, v, cor)
            ax.text(x + larg / 2, v + maximo * 0.012, texto(v), ha="center", va="bottom",
                    fontsize=10.5, fontweight="bold")
    ax.set_xticks(range(len(categorias)), categorias)
    ax.tick_params(axis="x", labelcolor=TINTA, pad=8)
    ax.set_yticks([])


def legenda(alvo, pares, **kw):
    marcas = [plt.Line2D([], [], marker="o", linestyle="", markersize=11, color=c) for _, c in pares]
    opcoes = dict(ncols=len(pares), handletextpad=0.2, columnspacing=1.6) | kw
    alvo.legend(marcas, [n for n, _ in pares], **opcoes)


def cor_texto(rgb):
    r, g, b = (np.array(to_rgb(rgb[:3])) ** 2.2)
    return "white" if 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.3 else TINTA


def azulejos(ax, linhas, colunas, valores, cmap, vmin, vmax, texto):
    """Mapa de calor com células arredondadas."""
    ax.set_xlim(-0.5, len(colunas) - 0.5)
    ax.set_ylim(len(linhas) - 0.5, -0.5)
    caixa = ax.get_position()
    larg, alt = ax.figure.get_size_inches()
    razao = (caixa.height * alt / len(linhas)) / (caixa.width * larg / len(colunas))
    for i, lin in enumerate(linhas):
        for j, col in enumerate(colunas):
            v = valores.get((lin, col))
            cor = TRILHO if v is None else cmap((v - vmin) / (vmax - vmin))
            ax.add_patch(FancyBboxPatch((j - 0.46, i - 0.43), 0.92, 0.86, linewidth=0,
                                        boxstyle="round,pad=0,rounding_size=0.14",
                                        mutation_aspect=1 / razao, facecolor=cor))
            if v is not None:
                ax.text(j, i, texto(v), ha="center", va="center", fontweight="bold",
                        color=cor_texto(cor))
    ax.set_xticks(range(len(colunas)), colunas)
    ax.set_yticks(range(len(linhas)), linhas)
    ax.xaxis.tick_top()
    ax.tick_params(labelcolor=TINTA)


def bolhas(ax, linhas, colunas, celulas, fonte=10):
    """Matriz de bolhas: cor = % não planejada; tamanho = nº de gestações."""
    ax.set_xlim(-0.5, len(colunas) - 0.5)
    ax.set_ylim(len(linhas) - 0.5, -0.5)
    for i in range(len(linhas)):
        for j in range(len(colunas)):
            c = celulas.get((linhas[i], colunas[j]))
            if c is None:
                ax.scatter(j, i, s=14, color="#DAD8EA", linewidth=0)
                continue
            p, n = c
            cor = RAMPA_ROSA(p / 100)
            if n < 10:  # grupo pequeno: cor lavada
                cor = tuple(0.3 * c + 0.7 for c in cor[:3])
            # área cresce com o nº de gestações até 150, com mínimo legível
            ax.scatter(j, i, s=460 + 440 * min(n, 150) / 150, color=cor, linewidth=0)
            ax.text(j, i, f"{p:.0f}", ha="center", va="center", fontsize=fonte,
                    fontweight="bold", color=cor_texto(cor))
    ax.set_xticks(range(len(colunas)), colunas)
    ax.set_yticks(range(len(linhas)), linhas)
    ax.xaxis.tick_top()
    ax.tick_params(labelcolor=TINTA)


def chave_bolhas(fig, y=0.03):
    """Explica a matriz: tamanho = gestações; bolha clara = menos de 10."""
    ax = fig.add_axes([0.1, y - 0.02, 0.8, 0.04])
    ax.axis("off")
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 1)
    for x, n, rotulo in ((1.2, 10, "10"), (2.6, 75, "75"), (4.2, 150, "150 ou mais gestações")):
        ax.scatter(x, 0.5, s=460 + 440 * n / 150, color=NEUTRO, linewidth=0, clip_on=False)
        ax.text(x + 0.45, 0.5, rotulo, va="center", fontsize=11)
    ax.scatter(8.1, 0.5, s=460, color=ROSA, alpha=0.3, linewidth=0, clip_on=False)
    ax.text(8.45, 0.5, "menos de 10", va="center", fontsize=11)


def medidor(ax, valor, maximo, cor, rotulo):
    """Meia rosca com o valor no centro."""
    ax.set_xlim(-1.1, 1.1)
    ax.set_ylim(-0.35, 1.1)
    ax.set_aspect("equal")
    ax.axis("off")
    ax.add_patch(Wedge((0, 0), 1, 0, 180, width=0.28, color=TRILHO, linewidth=0))
    ax.add_patch(Wedge((0, 0), 1, 180 * (1 - valor / maximo), 180, width=0.28, color=cor, linewidth=0))
    ax.text(0, 0.05, dec(valor), ha="center", fontsize=24, fontweight="bold")
    ax.text(0, -0.25, rotulo, ha="center", fontsize=12, color=TINTA2)


def rotular(ax, pontos, textos, raios):
    """Rótulos que se afastam das bolhas e uns dos outros, ligados por uma linha fina (em pontos)."""
    escala = 72 / ax.figure.dpi
    p = ax.transData.transform(pontos) * escala
    r = np.array(raios)
    ocupados = [(x, y, raio) for (x, y), raio in zip(p, r)]
    angulos = np.radians([90, 45, 135, 0, 180, 270, 315, 225])
    for i in np.lexsort((p[:, 0],)):
        for dist in range(9, 80, 5):
            opcoes = [p[i] + (r[i] + dist) * np.array([np.cos(a), np.sin(a)]) for a in angulos]
            livres = [o for o in opcoes
                      if all(np.hypot(o[0] - x, o[1] - y) > raio + 8 for x, y, raio in ocupados)]
            if livres:
                break
        alvo = livres[0] if livres else opcoes[0]
        ocupados.append((alvo[0], alvo[1], 9))
        ax.annotate(textos[i], pontos[i], xytext=alvo - p[i], textcoords="offset points",
                    ha="center", va="center", fontsize=11, fontweight="bold", zorder=5,
                    arrowprops=dict(arrowstyle="-", color=TINTA2, linewidth=0.8) if dist > 9 else None)


def nome_bairro(nome, maximo=27):
    nome = nome.title()
    for p in ("De", "Do", "Da", "Dos", "Das", "E"):
        nome = nome.replace(f" {p} ", f" {p.lower()} ")
    for longo, curto in (("Conjunto Habitacional", "Conj. Hab."), ("Loteamento", "Lot."),
                         ("Residencial", "Res."), ("Distrito Industrial", "Dist. Ind."),
                         ("Prolongamento", "Prol.")):
        nome = nome.replace(longo, curto)
    nome = re.sub(r"\b(Ii|Iii|Iv)\b", lambda m: m[0].upper(), nome)
    return nome if len(nome) <= maximo else nome[: maximo - 1].rstrip() + "…"


# ------------------------------------------------------------------ Consulta 1
def consulta1():
    regioes, bairros = consultar("consulta1_drill_down.sql")
    total = [r for r in regioes if r["ano"] is None]
    total.sort(key=lambda r: (not r["regiao"].startswith("Região"), r["regiao"]))
    nomes = [r["regiao"] for r in total]

    fig, (a, b) = plt.subplots(1, 2, figsize=(13, 6.4), sharey=True)
    fig.subplots_adjust(top=0.82, wspace=0.08)
    qtd = [r["qtd_acompanhamentos"] for r in total]
    prop = [r["prop_alto_risco"] for r in total]
    barras_h(a, nomes, qtd, [ROXO] * len(qtd), milhar, max(qtd))
    barras_h(b, nomes, prop, [ROSA] * len(prop), lambda v: f"{dec(v)}%", 40)
    a.set_title("Gestações acompanhadas", pad=12)
    b.set_title("Alto risco", pad=12)
    titulo(fig, "Onde estão as gestações · 2022 a 2025")
    salvar(fig, "c1a_regioes.png")

    por_ano = [r for r in regioes if r["ano"] is not None]
    anos = sorted({r["ano"] for r in por_ano})
    fig, (a, b) = plt.subplots(1, 2, figsize=(13, 7))
    fig.subplots_adjust(top=0.8, wspace=0.12)
    q = {(r["regiao"], r["ano"]): r["qtd_acompanhamentos"] for r in por_ano}
    p = {(r["regiao"], r["ano"]): r["prop_alto_risco"] for r in por_ano if r["prop_alto_risco"] is not None}
    azulejos(a, nomes, anos, q, RAMPA_ROXA, 0, max(q.values()), milhar)
    azulejos(b, nomes, anos, p, RAMPA_ROSA, 0, max(p.values()), lambda v: f"{v:.0f}%")
    b.set_yticks([])
    a.set_title("Gestações acompanhadas", pad=32)
    b.set_title("Alto risco", pad=32)
    titulo(fig, "Evolução por região")
    salvar(fig, "c1b_regioes_por_ano.png")

    media = {r["regiao"]: r["prop_alto_risco"] for r in total}
    grupos = {}
    for r in so_regioes(bairros):
        if r["qtd_acompanhamentos"] >= 15 and r["prop_alto_risco"] is not None:
            grupos.setdefault(r["regiao"], []).append(r)
    # os distritos (Regiões 8 e 9) têm um bairro só, não há o que detalhar
    grupos = {k: v for k, v in grupos.items() if len(v) > 1}
    fig, eixos = plt.subplots(4, 2, figsize=(15, 18))
    fig.subplots_adjust(top=0.91, hspace=0.3, wspace=0.6)
    for ax, (reg, itens) in zip(eixos.flat, sorted(grupos.items())):
        itens = sorted(itens, key=lambda r: -r["qtd_acompanhamentos"])[:6]
        itens.sort(key=lambda r: -r["prop_alto_risco"])
        cores = [ROSA if r["prop_alto_risco"] > media[reg] else VERDE for r in itens]
        barras_h(ax, [f"{nome_bairro(r['bairro'])} ({milhar(r['qtd_acompanhamentos'])})" for r in itens],
                 [r["prop_alto_risco"] for r in itens], cores, lambda v: f"{v:.0f}%", 70)
        ax.plot([media[reg]] * 2, [-0.5, len(itens) - 0.5], color=TINTA, linewidth=1.5, linestyle=(0, (2, 2)))
        ax.set_title(f"{reg} · média {media[reg]:.0f}%", pad=8)
    for ax in eixos.flat[len(grupos):]:
        ax.axis("off")
        legenda(ax, [("Acima da média da região", ROSA), ("Até a média da região", VERDE)],
                loc="center", ncols=1, fontsize=15)
        ax.text(0.5, 0.25, "(nº de gestações)", transform=ax.transAxes, ha="center", color=TINTA2, fontsize=13)
    fig.suptitle("Alto risco nos maiores bairros · 2022 a 2025", x=0.02, y=0.955, ha="left")
    salvar(fig, "c1c_bairros.png")


# ------------------------------------------------------------------ Consulta 2
CATEGORIAS = [("consultas", "Consultas", ROXO), ("testes_rapidos", "Testes rápidos", ROSA),
              ("exames_laboratoriais", "Exames de laboratório", AMARELO), ("saude_bucal", "Saúde bucal", VERDE)]


def area(ax, x, y, cor):
    ax.plot(x, y, color=cor, linewidth=3, solid_capstyle="round", zorder=3)
    grad = np.linspace(0, 0.3, 128).reshape(-1, 1)
    rgba = np.ones((128, 1, 4)) * np.array([*to_rgb(cor), 1])
    rgba[..., 3] = grad
    im = ax.imshow(rgba, extent=[x[0], x[-1], 0, max(y)], origin="lower", aspect="auto", zorder=1)
    pol = ax.fill_between(x, y, alpha=0)
    im.set_clip_path(pol.get_paths()[0], ax.transData)


def consulta2():
    (dados,) = consultar("consulta2_roll_up.sql")
    # maio de 2026 só vai até o dia 12 (data de corte): o mensal para em abril
    mes = [r for r in dados if r["nivel"] == "mes" and (r["ano"], r["mes"]) < (2026, 5)]
    x = [r["ano"] + (r["mes"] - 1) / 12 for r in mes]
    paineis = CATEGORIAS + [("primeiras_consultas", "Primeiras consultas (novas gestações)", "#2A2394")]
    fig, eixos = plt.subplots(5, 1, figsize=(13, 13), sharex=True)
    fig.subplots_adjust(top=0.91, hspace=0.4)
    for ax, (campo, nome, cor) in zip(eixos, paineis):
        y = [r[campo] for r in mes]
        area(ax, x, y, cor)
        ax.scatter(x[-1], y[-1], s=80, color=cor, edgecolor=FUNDO, linewidth=2, zorder=4)
        ax.text(x[-1] + 0.05, y[-1], milhar(y[-1]), va="center", fontweight="bold")
        ax.set_xlim(2021.95, x[-1] + 0.25)
        topo = 1500 if campo in ("consultas", "testes_rapidos", "exames_laboratoriais") else \
            500 if campo == "saude_bucal" else 250
        assert max(y) <= topo, f"{campo} passa do eixo"
        ax.set_ylim(0, topo * 1.05)
        ax.set_yticks([0, topo // 2, topo], [milhar(v) for v in (0, topo // 2, topo)])
        ax.grid(axis="y", color=TRILHO, linewidth=1.2)
        ax.set_axisbelow(True)
        ax.set_title(nome, pad=6)
    eixos[-1].set_xticks(range(2022, 2027), range(2022, 2027))
    fig.suptitle("Mês a mês", x=0.06, y=0.965, ha="left")
    salvar(fig, "c2a_mensal.png")

    fig, eixos = plt.subplots(3, 1, figsize=(14, 14))
    fig.subplots_adjust(top=0.9, hspace=0.35)
    for ax, nivel, letra in zip(eixos, ("bimestre", "quadrimestre", "ano"), ("B", "Q", "")):
        linhas = [r for r in dados if r["nivel"] == nivel]
        ax.set_xlim(-0.6, len(linhas) - 0.4)
        topo = max(r["total_procedimentos"] for r in linhas) * 1.12
        ax.set_ylim(0, topo)
        folga = topo * 0.006
        for i, r in enumerate(linhas):
            incompleto = (r["ano"] == 2026 and (nivel == "ano" or r[nivel] == {"bimestre": 3, "quadrimestre": 2}[nivel]))
            base = 0
            for k, (campo, _, cor) in enumerate(CATEGORIAS):
                v = r[campo]
                barra(ax, i - 0.36, base, 0.72, max(v - folga, 0), cor,
                      raio=6 if k == 3 else 0.01, alpha=0.4 if incompleto else 1)
                base += v
            if nivel != "bimestre":
                ax.text(i, base + topo * 0.015, milhar(base), ha="center", fontweight="bold", fontsize=11)
        rot = [f"{letra}{r[nivel]}" if nivel != "ano" else str(r["ano"]) for r in linhas]
        ax.set_xticks(range(len(linhas)), rot)
        ax.tick_params(axis="x", labelcolor=TINTA)
        if nivel != "ano":
            for ano in range(2022, 2027):
                pos = [i for i, r in enumerate(linhas) if r["ano"] == ano]
                ax.text(np.mean(pos), -topo * 0.15, ano, ha="center", fontweight="bold", color=TINTA2)
        ax.set_yticks([])
        ax.set_title(f"Por {nivel}", pad=6)
    fig.suptitle("Procedimentos: do bimestre ao ano", x=0.06, y=0.97, ha="left")
    legenda(fig, [(n, c) for _, n, c in CATEGORIAS] + [("Período incompleto", NEUTRO)],
            loc="upper left", bbox_to_anchor=(0.05, 0.95))
    salvar(fig, "c2b_rollup.png")

    quad = [r for r in dados if r["nivel"] == "quadrimestre" and (r["ano"], r["quadrimestre"]) < (2026, 2)]
    fig, ax = plt.subplots(figsize=(13, 4.6))
    fig.subplots_adjust(top=0.82)
    ax.set_xlim(-0.6, len(quad) - 0.4)
    ax.set_ylim(0, 680)
    for i, r in enumerate(quad):
        v = r["primeiras_consultas"]
        barra(ax, i - 0.34, 0, 0.68, v, ROXO if r["ano"] % 2 == 0 else VERDE, raio=8)
        ax.text(i, v + 10, milhar(v), ha="center", fontweight="bold")
    ax.set_xticks(range(len(quad)), [f"Q{r['quadrimestre']}\n{r['ano'] if r['quadrimestre'] == 2 or r['ano'] == 2026 else ''}" for r in quad])
    ax.tick_params(axis="x", labelcolor=TINTA)
    ax.set_yticks([])
    titulo(fig, "Novas gestações por quadrimestre")
    salvar(fig, "c2c_primeiras_quadrimestre.png")


# ------------------------------------------------------------------ Consulta 3
def consulta3():
    (dados,) = consultar("consulta3_slice_dice.sql")
    metricas = [("prop_alto_risco", "Alto\nrisco"), ("prop_a", "Início até\n12 semanas"), ("prop_b", "7 consultas\nou mais"),
                ("prop_g", "Testes no\n1º trimestre"), ("prop_h", "Testes no\n3º trimestre"), ("prop_k", "Saúde\nbucal")]
    fig = plt.figure(figsize=(14, 9))
    ax = fig.add_axes([0.04, 0.46, 0.92, 0.38])
    barras_grupo(ax, [n for _, n in metricas],
                 [(r["faixaetaria"], COR_FAIXA[r["faixaetaria"]], [r[c] for c, _ in metricas]) for r in dados],
                 lambda v: f"{v:.0f}%", 95)
    for i, r in enumerate(dados):
        m = fig.add_axes([0.06 + i * 0.31, 0.02, 0.26, 0.25])
        medidor(m, r["media_c3"], 46, COR_FAIXA[r["faixaetaria"]], r["faixaetaria"])
    fig.text(0.05, 0.31, "Pontuação média (de 0 a 46)", fontsize=14, fontweight="bold")
    regs = dados[0]["regioes"].replace("Região ", "").split(", ")
    titulo(fig, f"Cuidado por idade · Regiões {', '.join(regs[:-1])} e {regs[-1]} · 2022 a 2025")
    legenda(fig, [(f"{r['faixaetaria']} ({milhar(r['qtd_acompanhamentos'])})", COR_FAIXA[r["faixaetaria"]]) for r in dados],
            loc="upper left", bbox_to_anchor=(0.03, 0.93))
    salvar(fig, "c3_faixa_etaria.png")


# ------------------------------------------------------------------ Consulta 4
def consulta4():
    (cubo,) = consultar("consulta4_pivot.sql")
    # "Nenhum" tem poucas gestações e fica só no SQL
    cubo = [r for r in cubo if r["nivelensino"] != "Nenhum"]
    niveis = ["Fundamental", "Médio", "Superior", "Não informado"]
    regioes = sorted({r["regiao"] for r in cubo})

    def celulas(linha, coluna):
        return {(linha(r), coluna(r)): (r["prop_nao_planejada"], r["informadas"]) for r in cubo}

    def matriz(nome, tit, linhas, colunas, linha, coluna, tamanho, bloco, topo, base=0.07, chave=0.03):
        fig, ax = plt.subplots(figsize=tamanho)
        fig.subplots_adjust(left=0.27, right=0.97, top=topo, bottom=base)
        bolhas(ax, linhas, colunas, celulas(linha, coluna))
        for i in range(bloco, len(linhas), bloco):
            ax.axhline(i - 0.5, color="#D5D3E6", linewidth=1.5)
        titulo(fig, tit)
        chave_bolhas(fig, chave)
        salvar(fig, nome)

    curto = {r: r.replace("Região ", "R") for r in regioes}
    def partes(nome, tit, grupos, itens, rotulo, colunas, linha, coluna, largura, passo):
        """Uma imagem por conjunto de grupos, com margens fixas em polegadas."""
        for k, (sufixo, grupo) in enumerate(grupos, 1):
            linhas = [rotulo(g, i) for g in grupo for i in itens]
            alt = passo * len(linhas) + 2.2
            matriz(f"{nome}_{k}.png", f"{tit} · {sufixo}", linhas, colunas, linha, coluna,
                   (largura, alt), len(itens), 1 - 1.2 / alt, 1.0 / alt, 0.4 / alt)

    trios = [regioes[i:i + 3] for i in range(0, len(regioes), 3)]
    partes("c4a_pivot_regiao_escolaridade", "Gravidez não planejada (%) · por idade",
           [(f"{curto[t[0]]} a {curto[t[-1]]}", t) for t in trios], niveis,
           lambda r, n: f"{curto[r]} · {n}", FAIXAS,
           lambda r: f"{curto[r['regiao']]} · {r['nivelensino']}", lambda r: r["faixaetaria"], 9, 0.46)
    matriz("c4b_pivot_escolaridade_faixa.png", "Gravidez não planejada (%) · por região",
           [f"{n} · {f}" for n in niveis for f in FAIXAS], regioes,
           lambda r: f"{r['nivelensino']} · {r['faixaetaria']}", lambda r: r["regiao"], (14, 9), 3, 0.87)
    partes("c4d_pivot_regiao_faixa", "Gravidez não planejada (%) · por escolaridade",
           [(f"{curto[t[0]]} a {curto[t[-1]]}", t) for t in trios], FAIXAS,
           lambda r, f: f"{curto[r]} · {f}", niveis,
           lambda r: f"{curto[r['regiao']]} · {r['faixaetaria']}", lambda r: r["nivelensino"], 10, 0.46)

    def prop(n, f):
        sel = [r for r in cubo if r["nivelensino"] == n and r["faixaetaria"] == f]
        tot = sum(r["informadas"] for r in sel)
        # grupos com menos de 10 gestações não são desenhados
        return 100 * sum(r["nao_planejadas"] for r in sel) / tot if tot >= 10 else None

    fig, ax = plt.subplots(figsize=(13, 6))
    fig.subplots_adjust(top=0.8)
    barras_grupo(ax, niveis, [(f, COR_FAIXA[f], [prop(n, f) for n in niveis]) for f in FAIXAS],
                 lambda v: f"{v:.0f}%", 100)
    titulo(fig, "Gravidez não planejada · escolaridade e idade")
    legenda(fig, list(COR_FAIXA.items()), loc="upper left", bbox_to_anchor=(0.1, 0.92))
    salvar(fig, "c4c_escolaridade_faixa.png")


# ------------------------------------------------------------------ Consulta 5
def consulta5():
    (dados,) = consultar("consulta5_drill_across.sql")
    d = so_regioes(dados)
    nomes = [r["regiao"] for r in d]
    praticas = {"prop_a": "Início até\n12 semanas", "prop_b": "7 consultas\nou mais", "prop_g": "Testes no\n1º trimestre",
                "prop_h": "Testes no\n3º trimestre", "prop_k": "Saúde\nbucal"}

    fig, (a, b) = plt.subplots(1, 2, figsize=(15, 8), gridspec_kw=dict(width_ratios=[3, 1.3]))
    fig.subplots_adjust(top=0.79, wspace=0.05)
    val = {(r["regiao"], rot): r[c] for r in d for c, rot in praticas.items()}
    azulejos(a, nomes, list(praticas.values()), val, RAMPA_ROXA, 0, 100, lambda v: f"{v:.0f}%")
    barras_h(b, nomes, [r["media_c3"] for r in d], [VERDE] * len(d), dec, 46)
    b.set_ylim(len(d) - 0.5, -0.5)
    b.set_yticks([])
    b.set_title("Pontuação (0 a 46)", pad=14)
    titulo(fig, "Boas práticas por região")
    salvar(fig, "c5a_boas_praticas_regiao.png")

    pares = [("consultas_por_gestacao", "prop_b", "Consultas por gestação", "7 consultas ou mais", ROXO),
             ("exames_por_gestacao", "prop_g", "Exames e testes por gestação", "Testes no 1º trimestre", ROSA),
             ("saude_bucal_por_gestacao", "prop_k", "Saúde bucal por gestação", "Saúde bucal", VERDE)]
    fig, eixos = plt.subplots(1, 3, figsize=(17, 7))
    fig.subplots_adjust(top=0.76, wspace=0.28)
    for ax, (cx, cy, rx, ry, cor) in zip(eixos, pares):
        x, y = (np.array([r[c] for r in d]) for c in (cx, cy))
        n = np.array([r["gestacoes"] for r in d], dtype=float)
        # polyfit minimiza (w·resíduo)²: raiz de n pondera cada região pelo nº de gestações
        k, c0 = np.polyfit(x, y, 1, w=np.sqrt(n))
        xs = np.array([x.min(), x.max()])
        ax.plot(xs, k * xs + c0, color=NEUTRO, linewidth=2.5, linestyle=(0, (2, 2)), zorder=1)
        ax.scatter(x, y, s=1100 * n / n.max(), color=cor, alpha=0.8, edgecolor=FUNDO, linewidth=2, zorder=2)
        ax.margins(0.17, 0.2)
        rotular(ax, np.column_stack([x, y]), [r.replace("Região ", "R") for r in nomes],
                np.sqrt(1100 * n / n.max()) / 2)
        ax.grid(color=TRILHO, linewidth=1.2)
        ax.set_axisbelow(True)
        ax.yaxis.set_major_formatter(lambda v, _: f"{v:.0f}%")
        ax.xaxis.set_major_formatter(lambda v, _: dec(v))
        ax.set_xlabel(rx, labelpad=8)
        ax.set_title(f"{ry}\nr = {dec(np.corrcoef(x, y)[0, 1], 2)}", pad=10)
    titulo(fig, "Mais procedimentos, mais boas práticas?")
    salvar(fig, "c5b_drill_across_dispersao.png")

    series = [("consultas_por_gestacao", "Consultas", ROXO), ("exames_por_gestacao", "Exames e testes", ROSA),
              ("saude_bucal_por_gestacao", "Saúde bucal", VERDE)]
    fig, ax = plt.subplots(figsize=(15, 6))
    fig.subplots_adjust(top=0.8)
    barras_grupo(ax, nomes, [(n, c, [r[k] for r in d]) for k, n, c in series], dec,
                 max(r[k] for r in d for k, _, _ in series) * 1.1)
    titulo(fig, "Procedimentos por gestação")
    legenda(fig, [(n, c) for _, n, c in series], loc="upper left", bbox_to_anchor=(0.1, 0.92))
    salvar(fig, "c5c_proc_por_gestacao.png")


# ------------------------------------------------------------------ Consulta 6
def consulta6():
    (dados,) = consultar("consulta6_desempenho.sql")
    # 2026 Q2 tem só 12 dias de maio
    q = [r for r in dados if r["quadrimestre"] and (r["ano"], r["quadrimestre"]) < (2026, 2)]
    x = list(range(len(q)))
    y = [r["media_c3"] for r in q]
    fig, (a, b) = plt.subplots(2, 1, figsize=(14, 8), sharex=True, gridspec_kw=dict(height_ratios=[3, 1]))
    fig.subplots_adjust(top=0.87, hspace=0.25)
    a.set_xlim(-0.6, len(q) - 0.4)
    area(a, x, y, ROXO)
    a.set_xlim(-0.6, len(q) - 0.4)
    a.set_ylim(0, 46)
    a.scatter(x, y, s=150, color=ROXO, edgecolor=FUNDO, linewidth=2.5, zorder=4)
    for xi, v in zip(x, y):
        a.text(xi, v + 2.2, dec(v), ha="center", fontweight="bold")
    a.set_yticks([0, 23, 46])
    a.grid(axis="y", color=TRILHO, linewidth=1.2)
    a.set_axisbelow(True)
    a.set_title("Pontuação média (0 a 46)", pad=8)
    b.set_ylim(0, max(r["gestacoes"] for r in q) * 1.25)
    for i, r in enumerate(q):
        barra(b, i - 0.34, 0, 0.68, r["gestacoes"], VERDE)
        b.text(i, r["gestacoes"] + b.get_ylim()[1] * 0.04, milhar(r["gestacoes"]), ha="center", fontsize=11, fontweight="bold")
    b.set_yticks([])
    b.set_title("Gestantes e puérperas ativas", pad=8)
    b.set_xticks(x, [f"Q{r['quadrimestre']}\n{r['ano'] if r['quadrimestre'] == 2 or r['ano'] == 2026 else ''}" for r in q])
    b.tick_params(axis="x", labelcolor=TINTA)
    titulo(fig, "Desempenho Gestacional por quadrimestre")
    salvar(fig, "c6_desempenho.png")


CONSULTAS = {"1": consulta1, "2": consulta2, "3": consulta3, "4": consulta4, "5": consulta5, "6": consulta6}

if __name__ == "__main__":
    for numero in sys.argv[1:] or CONSULTAS:
        print(f"Consulta {numero}")
        CONSULTAS[numero]()
