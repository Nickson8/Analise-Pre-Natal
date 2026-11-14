"""Conexão somente leitura ao banco do E-SUS a partir das variáveis ESUS_*."""

from __future__ import annotations

import os
from pathlib import Path

import psycopg

REQUIRED = ("ESUS_HOST", "ESUS_DB", "ESUS_USER", "ESUS_PASSWORD")


def load_env(path: Path | str = ".env") -> None:
    """Carrega um arquivo .env simples (CHAVE=valor) sem sobrescrever o ambiente.

    Em Docker, o compose já injeta as variáveis via env_file e o arquivo é opcional.
    """
    p = Path(path)
    if not p.is_file():
        return
    for raw in p.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        key = key.strip().removeprefix("export ").strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
            value = value[1:-1]
        os.environ.setdefault(key, value)


def connect(**overrides) -> psycopg.Connection:
    """Abre uma conexão somente leitura ao E-SUS."""
    load_env()
    missing = [k for k in REQUIRED if not os.environ.get(k)]
    if missing:
        raise RuntimeError(f"variáveis ausentes no ambiente/.env: {', '.join(missing)}")
    params = dict(
        host=os.environ["ESUS_HOST"],
        port=os.environ.get("ESUS_PORT") or "5432",
        dbname=os.environ["ESUS_DB"],
        user=os.environ["ESUS_USER"],
        password=os.environ["ESUS_PASSWORD"],
        sslmode=os.environ.get("ESUS_SSLMODE") or "require",
        application_name="dw_prenatal",
    )
    params.update(overrides)
    conn = psycopg.connect(**params)
    conn.read_only = True
    return conn
