"""Bairro e região pelo de-para manual (especificação do ETL, 5.3, regras 2 a 4; ADR 0010).

Reutilizável: a Localidade Residencial aplica sobre o bairro e o CEP da Residência, e a Unidade
(5.4) sobre NO_BAIRRO e CO_CEP do CNES. A regra 1 ("Outro município") é só da residência e fica
em dimensoes/localidade_residencial.py.

2. Grafia: maiúsculas, sem acento, cada sequência que não é letra nem dígito vira um espaço, sem
   espaços nas pontas. Vazia → bairro = regiao = "Não informado".
3. bairro = coluna `bairro` de bairros.csv para a grafia; ausente → a própria grafia (listada na
   conferência).
4. regiao: CEP 13578 → "Região 8", 13579 → "Região 9"; senão a coluna `regiao` do de-para;
   grafia ausente → "Não mapeado".
"""

from __future__ import annotations

import re
import unicodedata

from pyspark.sql import Column, DataFrame, SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import StringType

from dw_prenatal.etl.spark import referencia, staging

NAO_INFORMADO = "Não informado"
NAO_MAPEADO = "Não mapeado"
# Distritos pelo CEP, antes do nome (ADR 0010).
CEP_DISTRITO = {"13578": "Região 8", "13579": "Região 9"}


def normalizar(texto: str | None) -> str | None:
    """Grafia normalizada (regra 2). Vazia → None."""
    if texto is None:
        return None
    s = unicodedata.normalize("NFKD", texto.upper())
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = re.sub(r"[^A-Z0-9]+", " ", s).strip()
    return s or None


_normalizar_udf = F.udf(normalizar, StringType())


def grafia(coluna: Column) -> Column:
    return _normalizar_udf(coluna)


def so_digitos(coluna: Column) -> Column:
    """Só os dígitos; vazio → nulo."""
    d = F.regexp_replace(coluna, r"[^0-9]", "")
    return F.when(d != "", d)


def _regiao_do_cep(cep: Column) -> Column:
    r = None
    for prefixo, regiao in CEP_DISTRITO.items():
        r = (F.when if r is None else r.when)(cep.startswith(prefixo), regiao)
    return r


def de_para(spark: SparkSession) -> DataFrame:
    return referencia(spark, "bairros").select("grafia", "bairro", "regiao")


def aplicar(spark: SparkSession, df: DataFrame, bairro: Column, cep: Column) -> DataFrame:
    """df com `bairro`, `regiao` e `grafia_sem_de_para` (a grafia quando não está no de-para, senão nulo).

    `bairro` e `cep` são as colunas de origem (ex.: no_bairro e ds_cep). Colunas `bairro`/`regiao`
    já existentes em df são substituídas.
    """
    dp = de_para(spark).select(F.col("grafia").alias("_dp_grafia"), F.col("bairro").alias("_dp_bairro"),
                               F.col("regiao").alias("_dp_regiao"))
    df = (df.withColumn("_grafia", grafia(bairro)).withColumn("_cep", so_digitos(cep))
          .drop("bairro", "regiao"))
    df = df.join(F.broadcast(dp), F.col("_grafia") == F.col("_dp_grafia"), "left")
    vazia = F.col("_grafia").isNull()
    sem_par = F.col("_dp_grafia").isNull()
    return (df
            .withColumn("bairro", F.when(vazia, NAO_INFORMADO).otherwise(F.coalesce("_dp_bairro", "_grafia")))
            .withColumn("regiao", F.when(vazia, NAO_INFORMADO).otherwise(
                F.coalesce(_regiao_do_cep(F.col("_cep")), F.col("_dp_regiao"), F.lit(NAO_MAPEADO))))
            .withColumn("grafia_sem_de_para", F.when(~vazia & sem_par, F.col("_grafia")))
            .drop("_grafia", "_cep", "_dp_grafia", "_dp_bairro", "_dp_regiao"))


def regioes_sem_evidencia(spark: SparkSession) -> list[str]:
    """Conferência extra da seção 7: toda `regiao` ≠ "Não mapeado" do de-para vem de um bairro de
    staging.regiao.bairros ou de um CEP de distrito.

    O que dá para conferir por máquina: (a) a região existe em regiao.bairros ou é de um CEP de
    distrito; (b) nas linhas de evidência "exato", o `bairro` normalizado está em regiao.bairros com a
    mesma região. Os apelidos (nome diferente do da lista) dependem da evidência escrita no CSV.
    Devolve uma descrição por linha que falha.
    """
    rc = [(normalizar(r["bairro"]), r["regiao"]) for r in staging(spark, "regiao.bairros").collect()]
    regioes = {reg for _, reg in rc} | set(CEP_DISTRITO.values())
    pares = set(rc)
    falhas = []
    for r in referencia(spark, "bairros").where(F.col("regiao") != NAO_MAPEADO).collect():
        if r["regiao"] not in regioes:
            falhas.append(f"{r['grafia']}: região {r['regiao']!r} não existe na Região Cidadã")
        elif r["evidencia"] == "exato" and (normalizar(r["bairro"]), r["regiao"]) not in pares:
            falhas.append(f"{r['grafia']}: {r['bairro']!r} ({r['regiao']}) não está na Região Cidadã")
    return falhas
