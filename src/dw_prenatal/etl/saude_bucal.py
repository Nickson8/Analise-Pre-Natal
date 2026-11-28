"""Atividades em saúde bucal (especificação do ETL, 4.3 linhas Atividade em saúde bucal, e 6.1 `cumpreK`).

Registros, ligados à Gestação pela ligação comum (etl/procedimentos.py):
- tb_fat_atendimento_odonto: CBO 1 da regra `saude_bucal`; co_dim_tipo_atendimento ≠ 5 (escuta inicial);
  participação 1 ou 3; equipe 1 da regra `saude_bucal`; unidade co_dim_unidade_saude_1.
- tb_fat_proced_atend (Ficha de Procedimentos): CBO e equipe da regra `saude_bucal`; unidade
  co_dim_unidade_saude.
Um Procedimento por registro, então a unidade é a do próprio registro (sem desempate).

FatoAcompanhamento: cumpreK = 1 se a Gestação tem ao menos uma atividade.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

from dw_prenatal.etl import procedimentos
from dw_prenatal.etl.dimensoes import tipo_procedimento
from dw_prenatal.etl.spark import staging

REGRA = "saude_bucal"
ESCUTA_INICIAL = 5   # co_dim_tipo_atendimento


def _odonto(spark: SparkSession) -> DataFrame:
    f = (staging(spark, "esus.tb_fat_atendimento_odonto")
         .where(procedimentos.presencial())
         .where(F.col("co_dim_tipo_atendimento") != ESCUTA_INICIAL))
    f = procedimentos.com_cbo(spark, f, "co_dim_cbo_1", REGRA)
    f = procedimentos.com_equipe(spark, f, "co_dim_equipe_1", REGRA)
    return f.select("co_fat_cidadao_pec", "co_dim_tempo", F.col("co_dim_unidade_saude_1").alias("co_dim_unidade"))


def _ficha(spark: SparkSession) -> DataFrame:
    f = staging(spark, "esus.tb_fat_proced_atend")
    f = procedimentos.com_cbo(spark, f, "co_dim_cbo", REGRA)
    f = procedimentos.com_equipe(spark, f, "co_dim_equipe", REGRA)
    return f.select("co_fat_cidadao_pec", "co_dim_tempo", F.col("co_dim_unidade_saude").alias("co_dim_unidade"))


def construir(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """Uma linha por Atividade em saúde bucal: idGestacao, dum, dia, tipo, co_dim_unidade (as linhas de
    Procedimento, no formato de fatos/procedimento.py)."""
    registros = _odonto(spark).unionByName(_ficha(spark))
    return (procedimentos.ligar(spark, gestacoes, registros)
            .withColumn("tipo", F.lit(tipo_procedimento.SAUDE_BUCAL))
            .select("idGestacao", "dum", "dia", "tipo", "co_dim_unidade"))


def por_gestacao(atividades: DataFrame) -> DataFrame:
    """idGestacao, cumpreK = 1, só das Gestações com atividade (as demais ficam com 0 no fato)."""
    return atividades.select("idGestacao").distinct().withColumn("cumpreK", F.lit(1))
