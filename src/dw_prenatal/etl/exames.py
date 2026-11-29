"""Exames avaliados e testes rápidos (especificação do ETL, 4.3 linhas Exame/teste, 4.4 e 6.1 `cumpreG`/`cumpreH`).

Registros, ligados à Gestação pela ligação comum (etl/procedimentos.py):
- tb_fat_atd_ind_procedimentos.co_dim_procedimento_avaliado: CBO 1 da regra `exame`; atendimento pai
  (co_fat_atd_ind → tb_fat_atendimento_individual) com participação 1 ou 3; unidade co_dim_unidade_saude_1.
- tb_fat_proced_atend_proced.co_dim_procedimento (Ficha de Procedimentos): CBO da regra `exame`; unidade
  co_dim_unidade_saude. Exames não filtram equipe.
O código (tb_dim_procedimento.co_proced) é convertido por ab-sigtap.csv e só ficam os SIGTAP de
tipo-procedimento.csv. Um Procedimento por (Gestação, SIGTAP convertido, dia), juntando as duas fontes,
com a unidade pelo desempate de 4.4.

FatoAcompanhamento: cumpreG = sífilis, HIV, hepatite B e hepatite C têm, cada um, um Procedimento no
1º trimestre; cumpreH = sífilis e HIV têm, cada um, um Procedimento no 3º trimestre.
"""

from __future__ import annotations

from pyspark.sql import Column, DataFrame, SparkSession
from pyspark.sql import functions as F

from dw_prenatal.etl import procedimentos
from dw_prenatal.etl.dimensoes import tipo_procedimento
from dw_prenatal.etl.spark import referencia, staging

REGRA = "exame"
AGRAVOS_G = ("Sífilis", "HIV", "Hepatite B", "Hepatite C")
AGRAVOS_H = ("Sífilis", "HIV")


def _sigtap(spark: SparkSession, dim_tipo: DataFrame) -> DataFrame:
    """co_dim_procedimento (id de tb_dim_procedimento) → tipo (SIGTAP convertido), só os códigos da dimensão."""
    ab = referencia(spark, "ab-sigtap")
    codigos = dim_tipo.where(F.col("codigo") != tipo_procedimento.SEM_CODIGO).select(F.col("codigo").alias("tipo"))
    return (staging(spark, "esus.tb_dim_procedimento")
            .join(F.broadcast(ab), F.col("co_proced") == F.col("codigo_ab"), "left")
            .select(F.col("co_seq_dim_procedimento").alias("co_dim_procedimento"),
                    F.coalesce("codigo_sigtap", "co_proced").alias("tipo"))
            .join(F.broadcast(codigos), "tipo"))


def _avaliados(spark: SparkSession) -> DataFrame:
    pai = (staging(spark, "esus.tb_fat_atendimento_individual")
           .where(procedimentos.presencial())
           .select(F.col("co_seq_fat_atd_ind").alias("co_fat_atd_ind")))
    f = staging(spark, "esus.tb_fat_atd_ind_procedimentos").join(pai, "co_fat_atd_ind", "left_semi")
    f = procedimentos.com_cbo(spark, f, "co_dim_cbo_1", REGRA)
    return f.select("co_fat_cidadao_pec", "co_dim_tempo",
                    F.col("co_dim_procedimento_avaliado").alias("co_dim_procedimento"),
                    F.lit(procedimentos.FONTE_ATENDIMENTO).alias("fonte"),
                    F.col("co_seq_fat_atend_ind_proced").alias("id_fato"),
                    F.col("co_dim_unidade_saude_1").alias("co_dim_unidade"))


def _ficha(spark: SparkSession) -> DataFrame:
    f = staging(spark, "esus.tb_fat_proced_atend_proced")
    f = procedimentos.com_cbo(spark, f, "co_dim_cbo", REGRA)
    return f.select("co_fat_cidadao_pec", "co_dim_tempo", "co_dim_procedimento",
                    F.lit(procedimentos.FONTE_FICHA).alias("fonte"),
                    F.col("co_seq_fat_proced_atend_proced").alias("id_fato"),
                    F.col("co_dim_unidade_saude").alias("co_dim_unidade"))


def construir(spark: SparkSession, gestacoes: DataFrame, dim_tipo: DataFrame) -> DataFrame:
    """Uma linha por Procedimento de exame: idGestacao, dum, dia, tipo (SIGTAP convertido), co_dim_unidade
    (as linhas de Procedimento, no formato de fatos/procedimento.py)."""
    registros = (_avaliados(spark).unionByName(_ficha(spark))
                 .join(F.broadcast(_sigtap(spark, dim_tipo)), "co_dim_procedimento")
                 .drop("co_dim_procedimento"))
    registros = procedimentos.ligar(spark, gestacoes, registros)
    chaves = ["idGestacao", "tipo", "dia"]
    trios = registros.select(*chaves, "dum").distinct()
    return trios.join(procedimentos.unidade_por(registros, chaves), chaves)


def por_gestacao(exames: DataFrame, dim_tipo: DataFrame) -> DataFrame:
    """idGestacao, cumpreG, cumpreH, só das Gestações com exame (as demais ficam com 0 no fato)."""
    agravos = tipo_procedimento.chaves(dim_tipo).join(dim_tipo.select("procKey", "agravo"), "procKey").drop("procKey")
    t = (exames.join(F.broadcast(agravos), "tipo").where(F.col("agravo").isin(*AGRAVOS_G))
         .withColumn("trimestre", procedimentos.trimestre(F.col("dum"), F.col("dia"))))

    def cumpre(agravos_exigidos: tuple[str, ...], trimestre: int) -> Column:
        no_trimestre = F.when((F.col("trimestre") == trimestre) & F.col("agravo").isin(*agravos_exigidos),
                              F.col("agravo"))
        return (F.size(F.collect_set(no_trimestre)) == len(agravos_exigidos)).cast("int")

    return t.groupBy("idGestacao").agg(cumpre(AGRAVOS_G, 1).alias("cumpreG"), cumpre(AGRAVOS_H, 3).alias("cumpreH"))
