"""Condições clínicas de condicoes.csv (especificação do ETL, seção 3): `gestacao` e `aborto`.

CIAP casa pelo código inteiro; CID-10 pelo prefixo (códigos sem ponto, como em tb_cid10.nu_cid10).
"""

from __future__ import annotations

from functools import reduce

from pyspark.sql import Column, SparkSession
from pyspark.sql import functions as F

from dw_prenatal.etl.spark import referencia


def codigos(spark: SparkSession, condicao: str) -> tuple[list[str], list[str]]:
    """(códigos CIAP, prefixos CID-10) da condição."""
    linhas = referencia(spark, "condicoes").where(F.col("condicao") == condicao).collect()
    if not linhas:
        raise RuntimeError(f"condicoes.csv: nenhuma linha para a condição {condicao!r}")
    ciap = sorted(r["codigo"] for r in linhas if r["sistema"] == "CIAP")
    cid = sorted(r["codigo"] for r in linhas if r["sistema"] == "CID10")
    return ciap, cid


def casa(spark: SparkSession, condicao: str, ciap: Column, cid: Column) -> Column:
    """Coluna booleana: o código CIAP ou o CID-10 da linha é da condição (nulos não casam)."""
    cods_ciap, prefixos_cid = codigos(spark, condicao)
    por_cid = reduce(lambda a, b: a | b, (cid.startswith(p) for p in prefixos_cid), F.lit(False))
    return F.coalesce(ciap.isin(cods_ciap), F.lit(False)) | F.coalesce(por_cid, F.lit(False))
