"""staging-extract: E-SUS → banco staging, esquema esus (especificação do ETL, seção 2).

Cada arquivo de sql/extracao/ vira uma tabela staging.esus.<tabela>, recriada a cada execução:
COPY (<sql>) TO STDOUT no E-SUS → COPY ... FROM STDIN no staging, em streaming. As colunas e os
tipos vêm da descrição do resultado (sem DDL manual). Antes de copiar, o bloqueio de colunas de
identificação pessoal roda sobre os nomes das colunas; coluna bloqueada aborta.

Fase 1 (01 a 22) não tem parâmetros. Fase 2 (30 a 35) recebe fat_cidadaos = os
co_seq_fat_cidadao_pec de staging.esus.tb_fat_cidadao_pec, gravada pela fase 1.

No fim, grava a tabela meta (Data de corte, versão do PEC, data/hora da extração).
Os caminhos são relativos à raiz do repositório (rode a partir dela).
"""

from __future__ import annotations

import argparse
import sys
import time
from datetime import date
from pathlib import Path

from psycopg import sql

from dw_prenatal import esus, pg
from dw_prenatal.bloqueio import BlockedColumnError, check

PASTA = Path("sql/extracao")
ESQUEMA = "esus"
DATA_CORTE = date(2026, 5, 12)  # ADR 0001, conferida com sql/profiling/03-data-de-corte.sql
VERSAO_PEC = "5.4.36"
PARAM_FASE_2 = "fat_cidadaos"


def tabela_de(arquivo: Path) -> str:
    """07-problema-evolucao.sql → tb_problema_evolucao; 04-ta-cidadao.sql → ta_cidadao."""
    nome = arquivo.stem.split("-", 1)[1].replace("-", "_")
    return nome if nome.startswith("ta_") else f"tb_{nome}"


def ler_sql(arquivo: Path) -> str:
    # A quebra de linha antes do ")" protege contra um comentário "--" na última linha.
    return arquivo.read_text(encoding="utf-8").strip().rstrip(";")


def selecionar(filtros: list[str]) -> list[Path]:
    arquivos = sorted(PASTA.glob("*.sql"))
    if not filtros:
        return arquivos
    escolhidos = [a for a in arquivos if any(a.name.startswith(f) or a.stem == f for f in filtros)]
    if not escolhidos:
        raise SystemExit(f"staging-extract: nenhum arquivo de {PASTA} casa com {filtros}")
    return escolhidos


def fat_cidadaos(stg) -> list[int]:
    with stg.cursor() as cur:
        cur.execute(sql.SQL("SELECT to_regclass({})").format(sql.Literal(f"{ESQUEMA}.tb_fat_cidadao_pec")))
        if cur.fetchone()[0] is None:
            raise RuntimeError(f"{ESQUEMA}.tb_fat_cidadao_pec não existe: rode a fase 1 (05-fat-cidadao-pec) antes")
        cur.execute(sql.SQL("SELECT co_seq_fat_cidadao_pec FROM {} ORDER BY 1").format(
            sql.Identifier(ESQUEMA, "tb_fat_cidadao_pec")))
        return [r[0] for r in cur.fetchall()]


def descrever(cur, consulta: str, params) -> list[tuple[str, str]]:
    """Nomes e tipos (format_type no E-SUS) das colunas do resultado, sem ler linhas."""
    cur.execute(f"SELECT * FROM (\n{consulta}\n) q LIMIT 0", params)
    colunas = cur.description
    cur.execute("SELECT format_type(t, NULL) FROM unnest(%s::oid[]) WITH ORDINALITY AS u(t, i) ORDER BY i",
                ([c.type_code for c in colunas],))
    tipos = [r[0] for r in cur.fetchall()]
    return [(c.name, t) for c, t in zip(colunas, tipos)]


def extrair(econn, stg, arquivo: Path, params) -> int:
    consulta = ler_sql(arquivo)
    tabela = sql.Identifier(ESQUEMA, tabela_de(arquivo))
    with econn.cursor() as ecur, stg.cursor() as scur:
        colunas = descrever(ecur, consulta, params)
        check([nome for nome, _ in colunas])
        defs = sql.SQL(", ").join(
            sql.SQL("{} {}").format(sql.Identifier(nome), sql.SQL(tipo)) for nome, tipo in colunas)
        scur.execute(sql.SQL("CREATE SCHEMA IF NOT EXISTS {}").format(sql.Identifier(ESQUEMA)))
        scur.execute(sql.SQL("DROP TABLE IF EXISTS {}").format(tabela))
        scur.execute(sql.SQL("CREATE TABLE {} ({})").format(tabela, defs))
        with ecur.copy(f"COPY (\n{consulta}\n) TO STDOUT", params) as origem, \
                scur.copy(sql.SQL("COPY {} FROM STDIN").format(tabela)) as destino:
            for bloco in origem:
                destino.write(bloco)
        n = scur.rowcount
    stg.commit()
    econn.commit()
    return n


def gravar_meta(stg) -> None:
    with stg.cursor() as cur:
        cur.execute("DROP TABLE IF EXISTS meta")
        cur.execute("CREATE TABLE meta (data_corte date NOT NULL, versao_pec text NOT NULL, "
                    "extraido_em timestamptz NOT NULL)")
        cur.execute("INSERT INTO meta VALUES (%s, %s, now())", (DATA_CORTE, VERSAO_PEC))
    stg.commit()


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="staging-extract", description=__doc__.splitlines()[0])
    ap.add_argument("arquivos", nargs="*", metavar="arquivo",
                    help=f"só estes arquivos de {PASTA} (prefixo, ex.: 07 ou 30-fat); padrão: todos, em ordem")
    args = ap.parse_args(argv)
    arquivos = selecionar(args.arquivos)

    inicio = time.monotonic()
    try:
        with esus.connect() as econn, pg.connect("staging") as stg:
            ids = None
            for arquivo in arquivos:
                params = None
                if f"%({PARAM_FASE_2})s" in arquivo.read_text(encoding="utf-8"):
                    if ids is None:
                        ids = fat_cidadaos(stg)
                        print(f"fase 2: {len(ids)} co_seq_fat_cidadao_pec", flush=True)
                    params = {PARAM_FASE_2: ids}
                t = time.monotonic()
                n = extrair(econn, stg, arquivo, params)
                print(f"{ESQUEMA}.{tabela_de(arquivo)}: {n} linhas em {time.monotonic() - t:.1f} s "
                      f"({arquivo.name})", flush=True)
            gravar_meta(stg)
    except BlockedColumnError as e:
        print(f"staging-extract: recusado: coluna(s) de identificação pessoal em {arquivo.name}: {e}",
              file=sys.stderr)
        return 3
    except Exception as e:  # noqa: BLE001 - erros do banco e de configuração
        print(f"staging-extract: erro: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    print(f"meta: data de corte {DATA_CORTE}, PEC {VERSAO_PEC}. Total: {time.monotonic() - inicio:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
