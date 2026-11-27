"""Conexão ao Postgres local (bancos staging e dw) a partir das variáveis PG_*, STAGING_DB e DW_DB.

Os padrões batem com o .env.example e o docker-compose.yml: fora do compose, localhost:5433;
dentro dele, o serviço app recebe PG_HOST=postgres e PG_PORT=5432.
"""

from __future__ import annotations

import os
from typing import Literal

import psycopg

from dw_prenatal.esus import load_env

Banco = Literal["staging", "dw"]

PADROES = {
    "PG_HOST": "localhost",
    "PG_PORT": "5433",
    "PG_USER": "dw_prenatal",
    "PG_PASSWORD": "dw_prenatal",
    "STAGING_DB": "staging",
    "DW_DB": "dw",
}


def _var(nome: str) -> str:
    return os.environ.get(nome) or PADROES[nome]


def config(banco: Banco) -> dict[str, str]:
    load_env()
    return {
        "host": _var("PG_HOST"),
        "port": _var("PG_PORT"),
        "dbname": _var("STAGING_DB" if banco == "staging" else "DW_DB"),
        "user": _var("PG_USER"),
        "password": _var("PG_PASSWORD"),
    }


def connect(banco: Banco, **overrides) -> psycopg.Connection:
    params = config(banco) | {"application_name": "dw_prenatal"} | overrides
    return psycopg.connect(**params)


def jdbc(banco: Banco) -> tuple[str, dict[str, str]]:
    """URL e propriedades para spark.read.jdbc / DataFrame.write.jdbc."""
    c = config(banco)
    url = f"jdbc:postgresql://{c['host']}:{c['port']}/{c['dbname']}"
    return url, {"user": c["user"], "password": c["password"], "driver": "org.postgresql.Driver"}
