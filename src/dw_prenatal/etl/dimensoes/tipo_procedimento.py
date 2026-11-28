"""5.6 Tipo de Procedimento: tipo-procedimento.csv + descrição dos SIGTAP do E-SUS.

23 membros, sem "Não informado". descricao vazia no CSV → tb_dim_procedimento.ds_proced do
mesmo co_proced. procKey = row_number() por (grupo, categoria, codigo).
Hierarquia: descricao ≤ categoria ≤ grupo.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl.spark import referencia, staging

TABELA = "dw.dim_tipo_procedimento"
MEMBROS = 23
COLUNAS = ["procKey", "codigo", "descricao", "categoria", "grupo", "agravo", "boaPratica"]
# Membros sem código SIGTAP (codigo = "Não se aplica"): identificados pela descricao.
SEM_CODIGO = "Não se aplica"
CONSULTA = "Consulta de pré-natal"
SAUDE_BUCAL = "Atividade em saúde bucal"


def construir(spark: SparkSession) -> DataFrame:
    regras = referencia(spark, "tipo-procedimento")
    # Um ds_proced por código (o menor id, caso o E-SUS um dia repita o código).
    por_codigo = Window.partitionBy("co_proced").orderBy("co_seq_dim_procedimento")
    sigtap = (staging(spark, "esus.tb_dim_procedimento")
              .withColumn("n", F.row_number().over(por_codigo)).where("n = 1")
              .select(F.col("co_proced").alias("codigo"), F.col("ds_proced")))
    dim = (regras.join(sigtap, "codigo", "left")
           .withColumn("descricao", F.coalesce(F.nullif(F.trim("descricao"), F.lit("")), F.col("ds_proced")))
           .withColumn("procKey", F.row_number().over(Window.orderBy("grupo", "categoria", "codigo")))
           .select(*COLUNAS)
           .cache())

    sem_descricao = [r["codigo"] for r in dim.where(F.col("descricao").isNull()).collect()]
    if sem_descricao:
        raise RuntimeError(f"Tipo de Procedimento: código(s) sem ds_proced no Staging: {sem_descricao}")
    n = dim.count()
    if n != MEMBROS:
        raise RuntimeError(f"Tipo de Procedimento: {n} membros, esperado {MEMBROS} (tipo-procedimento.csv)")
    return dim


def chaves(dim: DataFrame) -> DataFrame:
    """tipo, procKey: tipo = o código SIGTAP ou, nos membros sem código, a descricao (CONSULTA, SAUDE_BUCAL).
    É a coluna `tipo` das linhas de Procedimento (fatos/procedimento.py)."""
    return dim.select(F.when(F.col("codigo") == SEM_CODIGO, F.col("descricao")).otherwise(F.col("codigo"))
                      .alias("tipo"), "procKey")
