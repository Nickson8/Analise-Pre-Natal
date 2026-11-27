"""staging-dump / staging-restore: o Staging circula como pg_dump -Fc do banco staging (ADR 0009).

staging-dump grava dumps/staging-<data de corte>-<data da extração>.dump (a pasta dumps/ é
ignorada pelo git; o arquivo vai para a pasta privada do Drive, nunca para o repositório).
staging-restore confere o arquivo, apaga e recria o banco staging e restaura o dump nele.
Os dois imprimem a contagem de linhas de cada tabela, para comparar a origem com a cópia.

Os binários pg_dump/pg_restore precisam ser da versão 16 ou mais nova (o servidor é o
postgres:16). A imagem do app já os traz; fora dela, use o pacote postgresql-client-16.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

from psycopg import sql

from dw_prenatal import pg

PASTA = Path("dumps")
VERSAO_MINIMA = 16


class Erro(Exception):
    pass


def binario(nome: str) -> str:
    caminho = shutil.which(nome)
    if caminho is None:
        raise Erro(f"{nome} não encontrado no PATH: instale o postgresql-client-16 ou rode pelo "
                   "docker compose run --rm app")
    saida = subprocess.run([caminho, "--version"], capture_output=True, text=True, check=True).stdout
    m = re.search(r"(\d+)(?:\.\d+)?", saida)
    if m is None or int(m.group(1)) < VERSAO_MINIMA:
        raise Erro(f"{nome} precisa ser da versão {VERSAO_MINIMA} ou mais nova; encontrado: {saida.strip()}")
    return caminho


def ambiente_e_conexao() -> tuple[dict[str, str], list[str]]:
    c = pg.config("staging")
    env = os.environ | {"PGPASSWORD": c["password"]}
    return env, ["-h", c["host"], "-p", c["port"], "-U", c["user"], "-d", c["dbname"]]


def contagens() -> dict[str, int]:
    """Linhas de cada tabela do banco staging (fora dos esquemas do sistema)."""
    with pg.connect("staging") as conn, conn.cursor() as cur:
        cur.execute("SELECT table_schema, table_name FROM information_schema.tables "
                    "WHERE table_type = 'BASE TABLE' "
                    "AND table_schema NOT IN ('pg_catalog', 'information_schema') ORDER BY 1, 2")
        tabelas = cur.fetchall()
        resultado = {}
        for esquema, tabela in tabelas:
            cur.execute(sql.SQL("SELECT count(*) FROM {}").format(sql.Identifier(esquema, tabela)))
            resultado[f"{esquema}.{tabela}"] = cur.fetchone()[0]
    return resultado


def imprimir(contagem: dict[str, int]) -> None:
    for tabela, n in contagem.items():
        print(f"  {tabela}: {n}")
    print(f"  {len(contagem)} tabelas, {sum(contagem.values())} linhas")


def nome_padrao() -> Path:
    with pg.connect("staging") as conn, conn.cursor() as cur:
        cur.execute("SELECT to_regclass('public.meta')")
        if cur.fetchone()[0] is None:
            raise Erro("tabela meta não existe no staging: rode o staging-extract antes, ou passe --out")
        cur.execute("SELECT data_corte, extraido_em::date FROM meta")
        corte, extracao = cur.fetchone()
    return PASTA / f"staging-{corte.isoformat()}-{extracao.isoformat()}.dump"


def dump(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="staging-dump", description="pg_dump -Fc do banco staging (ADR 0009)")
    ap.add_argument("--out", type=Path,
                    help=f"arquivo de saída; padrão: {PASTA}/staging-<data de corte>-<data da extração>.dump")
    args = ap.parse_args(argv)
    try:
        pg_dump = binario("pg_dump")
        saida = args.out or nome_padrao()
        saida.parent.mkdir(parents=True, exist_ok=True)
        env, conexao = ambiente_e_conexao()
        subprocess.run([pg_dump, "-Fc", "--no-owner", "--no-acl", "-f", str(saida), *conexao],
                       env=env, check=True)
        print(f"staging-dump: {saida} ({saida.stat().st_size / 2**20:.1f} MiB)")
        imprimir(contagens())
    except Erro as e:
        print(f"staging-dump: {e}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as e:
        print(f"staging-dump: pg_dump falhou (código {e.returncode})", file=sys.stderr)
        return 1
    except Exception as e:  # noqa: BLE001 - erros do banco e de configuração
        print(f"staging-dump: erro: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    return 0


def recriar_banco() -> None:
    nome = pg.config("staging")["dbname"]
    with pg.connect("staging", dbname="postgres", autocommit=True) as conn:
        # WITH (FORCE) derruba conexões abertas (ex.: um psql esquecido ou uma sessão do Spark).
        conn.execute(sql.SQL("DROP DATABASE IF EXISTS {} WITH (FORCE)").format(sql.Identifier(nome)))
        conn.execute(sql.SQL("CREATE DATABASE {}").format(sql.Identifier(nome)))


def restore(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="staging-restore",
                                 description="apaga e recria o banco staging a partir de um dump (ADR 0009)")
    ap.add_argument("arquivo", type=Path, help="dump gerado pelo staging-dump (pg_dump -Fc)")
    args = ap.parse_args(argv)
    try:
        pg_restore = binario("pg_restore")
        if not args.arquivo.is_file():
            raise Erro(f"arquivo não encontrado: {args.arquivo}")
        # Confere que o arquivo é um dump legível antes de apagar o banco atual.
        lista = subprocess.run([pg_restore, "--list", str(args.arquivo)], capture_output=True, text=True)
        if lista.returncode != 0:
            raise Erro(f"{args.arquivo} não é um dump válido: {lista.stderr.strip()}")
        recriar_banco()
        env, conexao = ambiente_e_conexao()
        subprocess.run([pg_restore, "--no-owner", "--no-acl", "--exit-on-error", *conexao, str(args.arquivo)],
                       env=env, check=True)
        print(f"staging-restore: {args.arquivo} restaurado")
        imprimir(contagens())
    except Erro as e:
        print(f"staging-restore: {e}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as e:
        print(f"staging-restore: pg_restore falhou (código {e.returncode}); o banco staging ficou incompleto, "
              "rode de novo", file=sys.stderr)
        return 1
    except Exception as e:  # noqa: BLE001 - erros do banco e de configuração
        print(f"staging-restore: erro: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(dump())
