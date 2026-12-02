"""5.1 Data: todos os dias de 1º de janeiro do ano da menor DUM até 31 de dezembro do ano da maior
DUM + 294 (o fim mais tardio possível). Os Procedimentos caem dentro das janelas [DUM, fim], então
também ficam cobertos. dataKey = row_number() pela data. Sem membro "Não informado".
Hierarquias: dia ≤ mes ≤ trimestre ≤ semestre ≤ ano e dia ≤ mes ≤ bimestre ≤ quadrimestre ≤ ano; diaSemana descritivo.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl.gestacao import DURACAO_MAXIMA

TABELA = "dw.dim_data"
COLUNAS = ["dataKey", "dia", "dataCompleta", "mes", "bimestre", "trimestre", "quadrimestre", "semestre", "ano", "diaSemana"]
# dayofweek(): 1 = domingo ... 7 = sábado.
DIAS_SEMANA = ["Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira",
               "Sexta-feira", "Sábado"]


def construir(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    limites = gestacoes.agg(F.min("dum").alias("ini"),
                            F.max(F.date_add("dum", DURACAO_MAXIMA)).alias("fim")).first()
    inicio, fim = limites["ini"].replace(month=1, day=1), limites["fim"].replace(month=12, day=31)
    nomes = F.array(*[F.lit(n) for n in DIAS_SEMANA])
    return (spark.range(1)
            .select(F.explode(F.sequence(F.lit(inicio), F.lit(fim))).alias("dia"))
            .withColumn("dataKey", F.row_number().over(Window.orderBy("dia")))
            .withColumn("dataCompleta", F.date_format("dia", "dd/MM/yyyy"))
            .withColumn("mes", F.month("dia"))
            .withColumn("bimestre", F.ceil(F.col("mes") / 2))
            .withColumn("trimestre", F.quarter("dia"))
            .withColumn("quadrimestre", F.ceil(F.col("mes") / 4))
            .withColumn("semestre", F.ceil(F.col("mes") / 6))
            .withColumn("ano", F.year("dia"))
            .withColumn("diaSemana", F.element_at(nomes, F.dayofweek("dia")))
            .select(*COLUNAS))
