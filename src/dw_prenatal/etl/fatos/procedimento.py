"""6.2 FatoProcedimento: uma linha por Procedimento.

Cada tipo (Consulta de pré-natal, saúde bucal, exame) só entrega as linhas, no formato:
    idGestacao, dum, dia, tipo, co_dim_unidade
com `tipo` = chave de tipo_procedimento.chaves() (descricao para consulta e saúde bucal, código SIGTAP
convertido para exame) e co_dim_unidade já resolvida pelo desempate de 4.4. Aqui saem as chaves,
trimestreGestacional e qtdProcedimentos = 1 (ADR 0011).
"""

from __future__ import annotations

from functools import reduce

from pyspark.sql import DataFrame
from pyspark.sql import functions as F

from dw_prenatal.etl import procedimentos
from dw_prenatal.etl.dimensoes import tipo_procedimento

TABELA = "dw.fato_procedimento"
LINHA = ["idGestacao", "dum", "dia", "tipo", "co_dim_unidade"]
COLUNAS = ["dataKey", "procKey", "unidadeKey", "lugarKey", "idGestacao", "trimestreGestacional",
           "qtdProcedimentos"]


def unir(*linhas: DataFrame) -> DataFrame:
    """União das linhas de Procedimento de cada tipo."""
    return reduce(DataFrame.unionByName, (df.select(*LINHA) for df in linhas))


def construir(linhas: DataFrame, dim_data: DataFrame, dim_tipo: DataFrame, unidades: DataFrame,
              lugares: DataFrame) -> DataFrame:
    """`unidades`: co_dim_unidade → unidadeKey (unidade.chave); `lugares`: idGestacao → lugarKey."""
    datas = dim_data.select("dia", "dataKey")
    tipos = tipo_procedimento.chaves(dim_tipo)
    f = (linhas.join(F.broadcast(datas), "dia", "left")
         .join(F.broadcast(tipos), "tipo", "left")
         .join(F.broadcast(unidades), "co_dim_unidade", "left")
         .join(lugares, "idGestacao", "left")
         .withColumn("unidadeKey", F.coalesce("unidadeKey", F.lit(0)))
         .withColumn("lugarKey", F.coalesce("lugarKey", F.lit(0)))
         .withColumn("trimestreGestacional", procedimentos.trimestre(F.col("dum"), F.col("dia")))
         .withColumn("qtdProcedimentos", F.lit(1)))
    return f.select(*COLUNAS)
