"""5.5 Características da Gestação (bugiganga): produto cartesiano dos domínios, 3 × 3 × 4 × 4 = 144
linhas, caracterKey = row_number() pela ordem dos domínios abaixo. Sem membro 0 separado.

planejamento: st_gravidez_planejada 1 → Sim, 0 → Não, nulo → Não informado.
risco: st_alto_risco 1 → Alto risco, 0 → Risco habitual.
tipoGravidez: tp_gravidez 1 → Única, 2 → Gemelar, 3 → Tripla ou mais, 4 ou nulo → Não informado.
desfecho: calculado na etapa Gestação (etl/gestacao.py).
"""

from __future__ import annotations

from itertools import product

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

TABELA = "dw.dim_caracteristicas_gestacao"
NI = "Não informado"
DOMINIOS = {
    "planejamento": ["Sim", "Não", NI],
    "risco": ["Alto risco", "Risco habitual", NI],
    "tipoGravidez": ["Única", "Gemelar", "Tripla ou mais", NI],
    "desfecho": ["Parto", "Aborto", "Em curso", NI],
}
ATRIBUTOS = list(DOMINIOS)
COLUNAS = ["caracterKey", *ATRIBUTOS]
MEMBROS = 144


def construir(spark: SparkSession) -> DataFrame:
    linhas = [(i, *c) for i, c in enumerate(product(*DOMINIOS.values()), start=1)]
    assert len(linhas) == MEMBROS
    return spark.createDataFrame(linhas, COLUNAS)


def atributos(gestacoes: DataFrame) -> DataFrame:
    """Acrescenta planejamento, risco e tipoGravidez (desfecho já vem da etapa Gestação)."""
    return (gestacoes
            .withColumn("planejamento", F.when(F.col("st_gravidez_planejada") == 1, "Sim")
                        .when(F.col("st_gravidez_planejada") == 0, "Não").otherwise(NI))
            .withColumn("risco", F.when(F.col("st_alto_risco") == 1, "Alto risco")
                        .when(F.col("st_alto_risco") == 0, "Risco habitual").otherwise(NI))
            .withColumn("tipoGravidez", F.when(F.col("tp_gravidez") == 1, "Única")
                        .when(F.col("tp_gravidez") == 2, "Gemelar")
                        .when(F.col("tp_gravidez") == 3, "Tripla ou mais").otherwise(NI)))


def chave(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """gestacoes (com os quatro atributos) + caracterKey."""
    return gestacoes.join(F.broadcast(construir(spark)), ATRIBUTOS, "left")
