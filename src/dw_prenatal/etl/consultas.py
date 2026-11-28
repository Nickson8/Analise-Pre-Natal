"""Consultas de pré-natal (especificação do ETL, 4.3 linha Consulta, 4.4 e 6.1).

Registro: tb_fat_atendimento_individual com pelo menos um tb_fat_atd_ind_problemas de condição
`gestacao` (tb_dim_ciap.nu_ciap ou tb_dim_cid.nu_cid); CBO 1 da regra `consulta`; participação 1 ou 3;
equipe 1 da regra `consulta`; ligado à Gestação pela ligação comum (etl/procedimentos.py).
Um Procedimento por (Gestação, dia), com a unidade do menor co_seq_fat_atd_ind do dia.

FatoAcompanhamento: qtdConsultas = dias distintos; igPrimeiraConsulta = floor((1º dia − DUM) / 7);
cumpreA = igPrimeiraConsulta ≤ 12 (1º dia até DUM + 90); cumpreB = qtdConsultas ≥ 7; unidade da
primeira consulta.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

from dw_prenatal.etl import procedimentos
from dw_prenatal.etl.condicoes import casa
from dw_prenatal.etl.dimensoes import tipo_procedimento
from dw_prenatal.etl.spark import staging

REGRA = "consulta"
IG_MAXIMA_A = 12        # semanas completas (DUM + 90 dias)
CONSULTAS_MINIMAS_B = 7


def _atendimentos_de_gestacao(spark: SparkSession) -> DataFrame:
    """co_fat_atd_ind com pelo menos um problema de condição `gestacao`."""
    prob = staging(spark, "esus.tb_fat_atd_ind_problemas").select("co_fat_atd_ind", "co_dim_ciap", "co_dim_cid")
    ciap = staging(spark, "esus.tb_dim_ciap").select(F.col("co_seq_dim_ciap").alias("co_dim_ciap"), "nu_ciap")
    cid = staging(spark, "esus.tb_dim_cid").select(F.col("co_seq_dim_cid").alias("co_dim_cid"), "nu_cid")
    return (prob.join(F.broadcast(ciap), "co_dim_ciap", "left").join(F.broadcast(cid), "co_dim_cid", "left")
            .where(casa(spark, "gestacao", F.col("nu_ciap"), F.col("nu_cid")))
            .select("co_fat_atd_ind").distinct())


def construir(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """Uma linha por Consulta de pré-natal: idGestacao, dum, dia, tipo, co_dim_unidade (as linhas de
    Procedimento, no formato de fatos/procedimento.py)."""
    fai = (staging(spark, "esus.tb_fat_atendimento_individual")
           .where(procedimentos.presencial())
           .join(_atendimentos_de_gestacao(spark), F.col("co_seq_fat_atd_ind") == F.col("co_fat_atd_ind"),
                 "left_semi"))
    fai = procedimentos.com_cbo(spark, fai, "co_dim_cbo_1", REGRA)
    fai = procedimentos.com_equipe(spark, fai, "co_dim_equipe_1", REGRA)
    fai = fai.select("co_fat_cidadao_pec", "co_dim_tempo",
                     F.lit(procedimentos.FONTE_ATENDIMENTO).alias("fonte"),
                     F.col("co_seq_fat_atd_ind").alias("id_fato"),
                     F.col("co_dim_unidade_saude_1").alias("co_dim_unidade"))
    registros = procedimentos.ligar(spark, gestacoes, fai)
    dias = registros.select("idGestacao", "dum", "dia").distinct()
    return (dias.join(procedimentos.unidade_por(registros, ["idGestacao", "dia"]), ["idGestacao", "dia"])
            .withColumn("tipo", F.lit(tipo_procedimento.CONSULTA)))


def por_gestacao(consultas: DataFrame) -> DataFrame:
    """idGestacao, qtdConsultas, igPrimeiraConsulta, cumpreA, cumpreB e co_dim_unidade da 1ª consulta,
    só das Gestações com consulta (as demais ficam com 0/nulo no fato)."""
    primeira = consultas.groupBy("idGestacao").agg(F.min("dia").alias("dia"), F.count("*").alias("qtdConsultas"))
    return (primeira.join(consultas, ["idGestacao", "dia"])
            .withColumn("igPrimeiraConsulta", F.floor(F.datediff("dia", "dum") / 7).cast("int"))
            .withColumn("cumpreA", (F.col("igPrimeiraConsulta") <= IG_MAXIMA_A).cast("int"))
            .withColumn("cumpreB", (F.col("qtdConsultas") >= CONSULTAS_MINIMAS_B).cast("int"))
            .select("idGestacao", "qtdConsultas", "igPrimeiraConsulta", "cumpreA", "cumpreB", "co_dim_unidade"))
