"""Membro 0 ("Não informado") sozinho, para as dimensões ainda não implementadas.

Localidade Residencial (ticket 07) e Unidade (ticket 08) já são referenciadas pelos fatos com
chave 0; até lá, a dimensão tem só esse membro para as FKs fecharem.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession

NI = "Não informado"


def membro_zero(spark: SparkSession, colunas: list[str]) -> DataFrame:
    """Uma linha: chave (primeira coluna) = 0 e os demais atributos "Não informado"."""
    return spark.createDataFrame([(0, *[NI] * (len(colunas) - 1))], colunas)
