"""esus-query: executa SQL versionado no E-SUS e imprime o resultado em Markdown ou CSV.

Antes de imprimir ou gravar qualquer dado, recusa resultados com colunas de
identificação pessoal (bloqueio por nome de coluna, sem opção para desligar).
"""

from __future__ import annotations

import argparse
import csv
import io
import sys
from pathlib import Path

from dw_prenatal.esus import connect

BLOCKED_EXACT = frozenset({
    "no_cidadao", "no_social", "no_mae", "no_pai",
    "nu_cpf", "nu_cns",
    "ds_logradouro", "nu_numero", "ds_complemento",
    "nu_telefone_celular", "nu_telefone_residencial", "nu_telefone_contato",
    "ds_email",
})
BLOCKED_SUBSTRINGS = ("cpf", "cns", "nome", "telefone", "email", "logradouro")


class BlockedColumnError(Exception):
    pass


def blocked_columns(names: list[str]) -> list[str]:
    out = []
    for name in names:
        n = name.lower()
        if n in BLOCKED_EXACT or any(s in n for s in BLOCKED_SUBSTRINGS):
            out.append(name)
    return out


def parse_params(items: list[str]) -> dict[str, str]:
    params = {}
    for item in items:
        key, sep, value = item.partition("=")
        if not sep or not key:
            raise SystemExit(f"parâmetro inválido (use nome=valor): {item!r}")
        params[key] = value
    return params


def _cell(value) -> str:
    return "" if value is None else str(value)


def render_markdown(columns: list[str], rows: list[tuple]) -> str:
    def esc(v) -> str:
        return ("NULL" if v is None else str(v)).replace("|", "\\|").replace("\n", " ")

    lines = ["| " + " | ".join(columns) + " |", "|" + "|".join("---" for _ in columns) + "|"]
    lines += ["| " + " | ".join(esc(v) for v in row) + " |" for row in rows]
    return "\n".join(lines) + "\n"


def render_csv(columns: list[str], rows: list[tuple]) -> str:
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(columns)
    w.writerows([_cell(v) for v in row] for row in rows)
    return buf.getvalue()


def header(fmt: str, source: str, params: dict[str, str]) -> str:
    ptxt = ", ".join(f"{k}={v}" for k, v in sorted(params.items())) or "—"
    if fmt == "md":
        return f"<!-- sql: {source} | parâmetros: {ptxt} -->\n\n"
    return f"# sql: {source}\n# parâmetros: {ptxt}\n"


def run(sql: str, params: dict[str, str]) -> tuple[list[str], list[tuple]]:
    with connect() as conn, conn.cursor() as cur:
        cur.execute(sql, params or None)
        if cur.description is None:
            return [], []
        columns = [d.name for d in cur.description]
        bad = blocked_columns(columns)
        if bad:
            raise BlockedColumnError(", ".join(bad))
        return columns, cur.fetchall()


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="esus-query", description=__doc__.splitlines()[0])
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("sql_file", nargs="?", help="arquivo .sql (ex.: sql/profiling/01-tema.sql)")
    src.add_argument("-c", "--command", help="SQL ad hoc")
    ap.add_argument("-p", "--param", action="append", default=[], metavar="nome=valor",
                    help="parâmetro nomeado, usado como %%(nome)s no SQL (repetível)")
    ap.add_argument("--format", choices=("md", "csv"), default="md")
    ap.add_argument("--out", type=Path, help="grava em arquivo, com cabeçalho (SQL e parâmetros)")
    args = ap.parse_args(argv)

    if args.sql_file:
        sql = Path(args.sql_file).read_text(encoding="utf-8")
        source = args.sql_file
    else:
        sql, source = args.command, "(ad hoc)"
    params = parse_params(args.param)

    try:
        columns, rows = run(sql, params)
    except BlockedColumnError as e:
        print(f"esus-query: recusado: coluna(s) de identificação pessoal no resultado: {e}",
              file=sys.stderr)
        return 3
    except Exception as e:  # noqa: BLE001 - erros do banco e de configuração
        print(f"esus-query: erro: {type(e).__name__}: {e}", file=sys.stderr)
        return 1

    body = (render_markdown if args.format == "md" else render_csv)(columns, rows) if columns else ""
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(header(args.format, source, params) + body, encoding="utf-8")
        print(f"{len(rows)} linha(s) gravada(s) em {args.out}", file=sys.stderr)
    else:
        sys.stdout.write(body)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
