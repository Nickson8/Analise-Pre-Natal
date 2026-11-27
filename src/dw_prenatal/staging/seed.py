"""staging-seed: CSVs do CNES e da Região Cidadã → esquemas cnes e regiao do banco staging.

Cada execução recria as tabelas numa única transação, então rodar de novo é seguro.
Todas as colunas são texto (CNES e CEP têm zeros à esquerda); os nomes das colunas
vêm do cabeçalho do CSV, em minúsculas. Campo vazio vira NULL.
Os caminhos são relativos à raiz do repositório (rode a partir dela).
"""

from __future__ import annotations

import csv
import sys
from dataclasses import dataclass

from psycopg import sql

from dw_prenatal import pg


@dataclass(frozen=True)
class Carga:
    arquivo: str
    esquema: str
    tabela: str
    delimitador: str


CARGAS = [
    Carga("data/cnes/estabelecimentos-354890-202609.csv", "cnes", "estabelecimentos", ";"),
    Carga("data/cnes/tipos-unidade-202609.csv", "cnes", "tipos_unidade", ";"),
    Carga("data/regiao-cidada/bairros.csv", "regiao", "bairros", ","),
]


def ler(carga: Carga) -> tuple[list[str], list[list[str | None]]]:
    with open(carga.arquivo, encoding="utf-8-sig", newline="") as f:
        linhas = list(csv.reader(f, delimiter=carga.delimitador))
    cabecalho = [c.strip().lower() for c in linhas[0]]
    dados = [[v if v != "" else None for v in linha] for linha in linhas[1:] if linha]
    for i, linha in enumerate(dados, start=2):
        if len(linha) != len(cabecalho):
            raise ValueError(f"{carga.arquivo}: linha {i} tem {len(linha)} colunas, esperado {len(cabecalho)}")
    return cabecalho, dados


def carregar(conn, carga: Carga) -> int:
    colunas, dados = ler(carga)
    tabela = sql.Identifier(carga.esquema, carga.tabela)
    defs = sql.SQL(", ").join(sql.SQL("{} text").format(sql.Identifier(c)) for c in colunas)
    with conn.cursor() as cur:
        cur.execute(sql.SQL("CREATE SCHEMA IF NOT EXISTS {}").format(sql.Identifier(carga.esquema)))
        cur.execute(sql.SQL("DROP TABLE IF EXISTS {}").format(tabela))
        cur.execute(sql.SQL("CREATE TABLE {} ({})").format(tabela, defs))
        with cur.copy(sql.SQL("COPY {} FROM STDIN").format(tabela)) as copy:
            for linha in dados:
                copy.write_row(linha)
        cur.execute(sql.SQL("SELECT count(*) FROM {}").format(tabela))
        n = cur.fetchone()[0]
    if n != len(dados):
        raise RuntimeError(f"{carga.esquema}.{carga.tabela}: {n} linhas carregadas, {len(dados)} no CSV")
    return n


def main() -> int:
    with pg.connect("staging") as conn:
        for carga in CARGAS:
            n = carregar(conn, carga)
            print(f"{carga.esquema}.{carga.tabela}: {n} linhas ({carga.arquivo})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
