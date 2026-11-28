"""5.7 Faixa Etária: gerada no código. Um membro por idade de 10 a 55 anos mais o membro 0
("Não informado"): 47 linhas. faixaKey = row_number() pela idade.
Hierarquia: idade ≤ faixaQuinquenal ≤ faixaEtaria.
"""

from __future__ import annotations

from pyspark.sql import Column, DataFrame, SparkSession
from pyspark.sql import functions as F

TABELA = "dw.dim_faixa_etaria"
COLUNAS = ["faixaKey", "idade", "faixaQuinquenal", "faixaEtaria"]
IDADE_MIN, IDADE_MAX = 10, 55
MEMBROS = IDADE_MAX - IDADE_MIN + 2
NI = "Não informado"


def _rotulo(idade: int) -> str:
    return f"{idade} anos"


def _quinquenal(idade: int) -> str:
    ini = min(idade - idade % 5, 50)  # a última faixa vai de 50 a 55
    fim = IDADE_MAX if ini == 50 else ini + 4
    return f"{ini} a {fim} anos"


def _faixa(idade: int) -> str:
    if idade <= 19:
        return "Até 19 anos"
    if idade <= 34:
        return "20 a 34 anos"
    return "35 anos ou mais"


def construir(spark: SparkSession) -> DataFrame:
    linhas = [(0, NI, NI, NI)] + [
        (i, _rotulo(idade), _quinquenal(idade), _faixa(idade))
        for i, idade in enumerate(range(IDADE_MIN, IDADE_MAX + 1), start=1)]
    assert len(linhas) == MEMBROS
    return spark.createDataFrame(linhas, COLUNAS)


def idade_plausivel(idade: Column) -> Column:
    """A idade, ou nula fora de 10 a 55."""
    return F.when(idade.between(IDADE_MIN, IDADE_MAX), idade)


def chave(spark: SparkSession, df: DataFrame, idade: str) -> DataFrame:
    """df + faixaKey pela coluna de idade (0 quando nula)."""
    dim = construir(spark).select(F.col("idade").alias("_rotulo"), "faixaKey")
    return (df.join(F.broadcast(dim), F.format_string("%d anos", F.col(idade)) == F.col("_rotulo"), "left")
            .withColumn("faixaKey", F.coalesce("faixaKey", F.lit(0))).drop("_rotulo"))
