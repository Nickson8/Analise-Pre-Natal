"""5.2 Escolaridade: domínio de escolaridade.csv, deduplicado.

Membro 0 = "Não informado" (códigos 1, 2, 3, nulo ou sem par no de-para); os códigos 4 a 15 recebem
escKey 1 a 12 pela ordem do código. Hierarquia: escolaridade ≤ nivelEnsino ≤ educacao; modalidade
descritivo. A Gestação usa o co_escolaridade atual da Gestante (ver chave()).
"""

from __future__ import annotations

import sys

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl.spark import referencia, staging

TABELA = "dw.dim_escolaridade"
COLUNAS = ["escKey", "escolaridade", "nivelEnsino", "educacao", "modalidade"]
NAO_INFORMADO = "Não informado"
MEMBROS = 13


def _de_para(spark: SparkSession) -> DataFrame:
    """co_escolaridade (int), atributos e escKey."""
    csv = referencia(spark, "escolaridade").withColumn("co_escolaridade", F.col("co_escolaridade").cast("int"))
    informado = F.col("escolaridade") != NAO_INFORMADO
    ordem = Window.partitionBy(informado).orderBy("co_escolaridade")
    return csv.withColumn("escKey", F.when(informado, F.row_number().over(ordem)).otherwise(0))


def _conferir_nomes(spark: SparkSession, de_para: DataFrame) -> None:
    """escolaridade deve ser igual a tb_escolaridade.no_escolaridade (5.2). Diferença só avisa."""
    esus = staging(spark, "esus.tb_escolaridade").select(
        F.col("co_escolaridade").cast("int").alias("co_escolaridade"), "no_escolaridade")
    diferentes = (de_para.where(F.col("escKey") != 0).join(esus, "co_escolaridade", "left")
                  .where(~F.col("escolaridade").eqNullSafe(F.col("no_escolaridade"))).collect())
    for r in diferentes:
        print(f"escolaridade: AVISO código {r['co_escolaridade']}: CSV {r['escolaridade']!r}, "
              f"E-SUS {r['no_escolaridade']!r}", file=sys.stderr)


def construir(spark: SparkSession) -> DataFrame:
    de_para = _de_para(spark)
    _conferir_nomes(spark, de_para)
    dim = de_para.select(*COLUNAS).dropDuplicates(["escKey"]).orderBy("escKey").cache()
    n = dim.count()
    if n != MEMBROS:
        raise RuntimeError(f"Escolaridade: {n} membros, esperado {MEMBROS} (escolaridade.csv)")
    return dim


def chave(spark: SparkSession, df: DataFrame, codigo: str = "co_escolaridade") -> DataFrame:
    """df com a coluna escKey (0 quando o código é nulo ou não está no de-para)."""
    m = _de_para(spark).select(F.col("co_escolaridade").alias("_cod"), "escKey")
    return (df.join(F.broadcast(m), F.col(codigo).cast("int") == F.col("_cod"), "left")
            .withColumn("escKey", F.coalesce("escKey", F.lit(0))).drop("_cod"))
