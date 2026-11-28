"""Conferência do DW (especificação do ETL, seção 7).

Compara cada métrica de data/referencia/esperado.csv com o banco dw, por igualdade exata.
Divergência → aviso no terminal + linha em dw.conferencia; a carga não falha. Uma métrica
de esperado.csv sem consulta aqui (ou o contrário) é erro de programação e aborta.
"""

from __future__ import annotations

import csv
import sys
from decimal import Decimal

from dw_prenatal import pg
from dw_prenatal.etl.spark import REFERENCIA

FA = "dw.fato_acompanhamento f"
FP = "dw.fato_procedimento p"
CARAC = f"{FA} JOIN dw.dim_caracteristicas_gestacao c USING (caracterKey)"
LUGAR = f"{FA} JOIN dw.dim_localidade_residencial l USING (lugarKey)"
PROC = f"{FP} JOIN dw.dim_tipo_procedimento t USING (procKey)"
UNID = "dw.dim_unidade u WHERE unidadeKey <> 0"

CONSULTAS: dict[str, str] = {
    "gestacoes": f"SELECT count(*) FROM {FA}",
    "desfecho_parto": f"SELECT count(*) FROM {CARAC} WHERE desfecho = 'Parto'",
    "desfecho_aborto": f"SELECT count(*) FROM {CARAC} WHERE desfecho = 'Aborto'",
    "desfecho_em_curso": f"SELECT count(*) FROM {CARAC} WHERE desfecho = 'Em curso'",
    "desfecho_nao_informado": f"SELECT count(*) FROM {CARAC} WHERE desfecho = 'Não informado'",
    "cumpre_a": f"SELECT coalesce(sum(cumpreA), 0) FROM {FA}",
    "cumpre_b": f"SELECT coalesce(sum(cumpreB), 0) FROM {FA}",
    "cumpre_k": f"SELECT coalesce(sum(cumpreK), 0) FROM {FA}",
    "cumpre_g": f"SELECT coalesce(sum(cumpreG), 0) FROM {FA}",
    "cumpre_h": f"SELECT coalesce(sum(cumpreH), 0) FROM {FA}",
    "procedimentos_consulta":
        f"SELECT coalesce(sum(qtdProcedimentos), 0) FROM {PROC} WHERE grupo = 'Consulta de pré-natal'",
    "procedimentos_saude_bucal":
        f"SELECT coalesce(sum(qtdProcedimentos), 0) FROM {PROC} WHERE grupo = 'Saúde bucal'",
    "procedimentos_exame":
        f"SELECT coalesce(sum(qtdProcedimentos), 0) FROM {PROC} WHERE grupo = 'Exame ou teste'",
    "unidades": f"SELECT count(*) FROM {UNID}",
    "unidades_com_regiao":
        f"SELECT count(*) FROM {UNID} AND regiaoUnidade NOT IN ('Não mapeado', 'Não informado')",
    "gestacoes_regiao_nao_mapeado": f"SELECT count(*) FROM {LUGAR} WHERE regiao = 'Não mapeado'",
    "gestacoes_outro_municipio": f"SELECT count(*) FROM {LUGAR} WHERE bairro = 'Outro município'",
    "gestacoes_regiao_8": f"SELECT count(*) FROM {LUGAR} WHERE regiao = 'Região 8'",
    "gestacoes_regiao_9": f"SELECT count(*) FROM {LUGAR} WHERE regiao = 'Região 9'",
    "gestacoes_escolaridade_nao_informado":
        f"SELECT count(*) FROM {FA} JOIN dw.dim_escolaridade e USING (escKey) "
        "WHERE escolaridade = 'Não informado'",
    "gestacoes_faixa_0": f"SELECT count(*) FROM {FA} WHERE faixaKey = 0",
    # Membro 0 ("Não informado") também conta: a cidade não é São Carlos.
    "gestacoes_cidade_nao_sao_carlos": f"SELECT count(*) FROM {LUGAR} WHERE cidade <> 'São Carlos'",
    "soma_qtd_procedimentos": f"SELECT coalesce(sum(qtdProcedimentos), 0) FROM {FP}",
    "linhas_fato_procedimento": f"SELECT count(*) FROM {FP}",
    "linhas_caracteristicas_gestacao": "SELECT count(*) FROM dw.dim_caracteristicas_gestacao",
    "linhas_faixa_etaria": "SELECT count(*) FROM dw.dim_faixa_etaria",
    "unidades_atencao_primaria": f"SELECT count(*) FROM {UNID} AND nivelAtencao = 'Atenção primária'",
    "unidades_atencao_especializada":
        f"SELECT count(*) FROM {UNID} AND nivelAtencao = 'Atenção especializada'",
}


def esperado() -> dict[str, Decimal]:
    with open(REFERENCIA / "esperado.csv", encoding="utf-8", newline="") as f:
        valores = {r["metrica"]: Decimal(r["valor"]) for r in csv.DictReader(f)}
    faltam, sobram = valores.keys() - CONSULTAS.keys(), CONSULTAS.keys() - valores.keys()
    if faltam or sobram:
        raise RuntimeError(f"esperado.csv e conferencia.CONSULTAS não batem: sem consulta {sorted(faltam)}, "
                           f"sem valor esperado {sorted(sobram)}")
    return valores


def registrar(cur, metrica: str, esperado: Decimal | None = None, obtido: Decimal | None = None,
              detalhe: str | None = None) -> None:
    diferenca = obtido - esperado if esperado is not None and obtido is not None else None
    cur.execute("INSERT INTO dw.conferencia (metrica, esperado, obtido, diferenca, detalhe) "
                "VALUES (%s, %s, %s, %s, %s)", (metrica, esperado, obtido, diferenca, detalhe))


def conferir(avisos: dict[str, list[str]] | None = None) -> int:
    """Roda a conferência e devolve o número de divergências.

    `avisos`: casos sem valor esperado, um item por linha (ex.: grafias de bairro ausentes do de-para).
    Cada item vira uma linha em dw.conferencia (metrica = a chave, detalhe = o item) e conta como
    divergência.
    """
    valores = esperado()
    divergencias = 0
    with pg.connect("dw") as conn, conn.cursor() as cur:
        for metrica, itens in (avisos or {}).items():
            for item in itens:
                divergencias += 1
                print(f"conferência: AVISO {metrica}: {item}", file=sys.stderr)
                registrar(cur, metrica, detalhe=item)
        for metrica, valor in valores.items():
            cur.execute(CONSULTAS[metrica])
            obtido = Decimal(cur.fetchone()[0])
            if obtido != valor:
                divergencias += 1
                print(f"conferência: AVISO {metrica}: esperado {valor}, obtido {obtido} "
                      f"(diferença {obtido - valor:+})", file=sys.stderr)
                registrar(cur, metrica, valor, obtido)
    n_avisos = sum(len(i) for i in (avisos or {}).values())
    print(f"conferência: {len(valores) - (divergencias - n_avisos)} de {len(valores)} métricas batem; "
          f"{n_avisos} aviso(s) sem valor esperado; {divergencias} divergência(s) em dw.conferencia")
    return divergencias
