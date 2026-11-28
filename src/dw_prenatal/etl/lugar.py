"""Nomes de lugar do E-SUS (no_localidade, no_uf, no_pais_portugues), que vêm em maiúsculas.

Especificação do ETL, fim da seção 3: primeira letra de cada palavra em maiúscula e
"da", "de", "do", "das", "dos" e "e" em minúsculas ("SÃO CARLOS" → "São Carlos").
Usado em Localidade Residencial (cidade/estado/pais) e em Unidade (cidadeUnidade...).
"""

from __future__ import annotations

import re

from pyspark.sql import Column, DataFrame, SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import StringType

from dw_prenatal.etl.spark import staging

MINUSCULAS = frozenset({"da", "de", "do", "das", "dos", "e"})


def _palavra(p: str, primeira: bool) -> str:
    p = p.lower()
    if p in MINUSCULAS and not primeira:
        return p
    # Maiúscula também depois de hífen e apóstrofo: "MOJI-MIRIM" → "Moji-Mirim", "D'OESTE" → "D'Oeste".
    return re.sub(r"(^|[-'’])(\w)", lambda m: m.group(1) + m.group(2).upper(), p)


def formatar(nome: str | None) -> str | None:
    if nome is None:
        return None
    palavras = nome.split()
    return " ".join(_palavra(p, i == 0) for i, p in enumerate(palavras)) or None


_formatar_udf = F.udf(formatar, StringType())


def nome_de_lugar(coluna: Column | str) -> Column:
    """Coluna Spark com o nome formatado. Nulo e vazio continuam nulos."""
    return _formatar_udf(F.col(coluna) if isinstance(coluna, str) else coluna)


# Município de São Carlos no PEC e os distritos que o PEC cadastra como municípios (seção 3).
SAO_CARLOS = 10057
DISTRITOS = (9269, 10020)  # Água Vermelha, Santa Eudóxia


def municipios(spark: SparkSession) -> DataFrame:
    """Uma linha por tb_localidade: co_localidade, co_ibge e cidade/estado/pais já formatados.

    Caminho tb_localidade → tb_uf → tb_pais (ADR 0011). Sem par na UF ou no país, o nome que falta
    fica nulo; quem usa troca por "Não informado".
    """
    loc = staging(spark, "esus.tb_localidade").select("co_localidade", "co_uf", "no_localidade", "co_ibge")
    uf = staging(spark, "esus.tb_uf").select("co_uf", "co_pais", "no_uf")
    pais = staging(spark, "esus.tb_pais").select("co_pais", "no_pais_portugues")
    return (loc.join(uf, "co_uf", "left").join(pais, "co_pais", "left")
            .select("co_localidade", "co_ibge",
                    nome_de_lugar("no_localidade").alias("cidade"),
                    nome_de_lugar("no_uf").alias("estado"),
                    nome_de_lugar("no_pais_portugues").alias("pais")))
