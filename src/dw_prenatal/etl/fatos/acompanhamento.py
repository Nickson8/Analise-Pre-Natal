"""6.1 FatoAcompanhamento: uma linha por Gestação.

dataKey = Data de referência (fim); escKey = escolaridade atual da Gestante; caracterKey = combinação
de planejamento, risco, tipoGravidez e desfecho; faixaKey pela idadeDesfecho (0 quando nula);
idadeDesfecho = anos completos da Gestante na Data de referência, nula fora de 10 a 55;
lugarKey = Localidade Residencial da Residência da Gestação (0 sem Residência).

Ainda sem Procedimentos (tickets 08 a 10): unidadeKey = 0, qtdConsultas = 0, igPrimeiraConsulta
nula e cumpreA..K = 0. pontuacaoC3 já usa a fórmula.
"""

from __future__ import annotations

from pyspark.sql import Column, DataFrame, SparkSession
from pyspark.sql import functions as F

from dw_prenatal.etl.dimensoes import caracteristicas_gestacao, escolaridade, faixa_etaria

TABELA = "dw.fato_acompanhamento"
COLUNAS = ["dataKey", "escKey", "lugarKey", "unidadeKey", "caracterKey", "faixaKey", "idGestacao",
           "acompanhamento", "qtdConsultas", "igPrimeiraConsulta", "idadeDesfecho",
           "cumpreA", "cumpreB", "cumpreG", "cumpreH", "cumpreK", "pontuacaoC3"]


def anos_completos(nascimento: Column, data: Column) -> Column:
    anos = F.year(data) - F.year(nascimento)
    antes_do_aniversario = (F.month(data) < F.month(nascimento)) | (
        (F.month(data) == F.month(nascimento)) & (F.dayofmonth(data) < F.dayofmonth(nascimento)))
    return anos - F.when(antes_do_aniversario, 1).otherwise(0)


def pontuacao_c3() -> Column:
    return 10 * F.col("cumpreA") + 9 * (F.col("cumpreB") + F.col("cumpreG") + F.col("cumpreH") + F.col("cumpreK"))


def construir(spark: SparkSession, gestacoes: DataFrame, dim_data: DataFrame, lugares: DataFrame) -> DataFrame:
    """`lugares`: idGestacao, lugarKey (localidade_residencial.chave)."""
    datas = dim_data.select(F.col("dia").alias("fim"), "dataKey")
    f = caracteristicas_gestacao.chave(spark, caracteristicas_gestacao.atributos(gestacoes))
    f = escolaridade.chave(spark, f)
    f = f.withColumn("idadeDesfecho", faixa_etaria.idade_plausivel(
        anos_completos(F.to_date("dt_nascimento"), F.col("fim"))))
    f = faixa_etaria.chave(spark, f, "idadeDesfecho")
    f = f.join(datas, "fim", "left")
    f = f.join(lugares, "idGestacao", "left").withColumn("lugarKey", F.coalesce("lugarKey", F.lit(0)))
    f = (f.withColumn("unidadeKey", F.lit(0))
         .withColumn("acompanhamento", F.lit(1))
         .withColumn("qtdConsultas", F.lit(0))
         .withColumn("igPrimeiraConsulta", F.lit(None).cast("int"))
         .withColumn("cumpreA", F.lit(0))
         .withColumn("cumpreB", F.lit(0))
         .withColumn("cumpreG", F.lit(0))
         .withColumn("cumpreH", F.lit(0))
         .withColumn("cumpreK", F.lit(0))
         .withColumn("pontuacaoC3", pontuacao_c3()))
    return f.select(*COLUNAS)
