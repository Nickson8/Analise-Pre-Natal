"""Partes comuns dos registros candidatos a Procedimento (especificação do ETL, 4.3 e 4.4).

Usadas pelas Consultas de pré-natal (etl/consultas.py), pela saúde bucal e pelos exames:

- ligar(): co_fat_cidadao_pec → tb_fat_cidadao_pec.co_cidadao → tb_prontuario.co_prontuario_grupo = grp
  da Gestação, e o dia do registro (co_dim_tempo → tb_dim_tempo.dt_registro) entre a DUM e a Data de
  referência, inclusive. Como as Gestações sobrepostas saíram, cada registro cai em no máximo uma.
- com_cbo() / com_equipe(): filtros de cbo.csv (prefixo de 4 dígitos de tb_dim_cbo.nu_cbo) e de
  tipo-equipe.csv (tb_dim_equipe.nu_ine → tb_equipe.nu_ine → tb_tipo_equipe.nu_ms).
- unidade_por(): uma unidade por Procedimento com o desempate de 4.4 (atendimento individual antes da
  Ficha de Procedimentos; na mesma fonte, o menor id do fato).
- trimestre(): trimestreGestacional pelos dias desde a DUM.
"""

from __future__ import annotations

from pyspark.sql import Column, DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl.spark import referencia, staging

# Participação do cidadão presencial (fim da seção 3).
PARTICIPACAO_PRESENCIAL = (1, 3)
# Limites do trimestre gestacional em dias desde a DUM (6.2): ≤ 97 → 1; 98 a 195 → 2; ≥ 196 → 3.
FIM_TRIMESTRE_1 = 97
INICIO_TRIMESTRE_3 = 196
# Fonte do registro para o desempate da unidade (4.4): menor vence.
FONTE_ATENDIMENTO = 0   # atendimento individual, odonto, procedimentos do atendimento individual
FONTE_FICHA = 1         # Ficha de Procedimentos (tb_fat_proced_atend*)


def ligar(spark: SparkSession, gestacoes: DataFrame, registros: DataFrame) -> DataFrame:
    """registros (com co_fat_cidadao_pec e co_dim_tempo) + idGestacao, dum e dia, só os que caem na
    janela [DUM, Data de referência] de uma Gestação do mesmo grupo de prontuários."""
    fc = staging(spark, "esus.tb_fat_cidadao_pec").select(
        F.col("co_seq_fat_cidadao_pec").alias("co_fat_cidadao_pec"), F.col("co_cidadao").alias("_cidadao"))
    pr = staging(spark, "esus.tb_prontuario").select(
        F.col("co_cidadao").alias("_cidadao"), F.col("co_prontuario_grupo").alias("grp"))
    tempo = staging(spark, "esus.tb_dim_tempo").select(
        F.col("co_seq_dim_tempo").alias("co_dim_tempo"), F.col("dt_registro").alias("dia"))
    g = gestacoes.select("idGestacao", "grp", "dum", "fim")
    return (registros.join(F.broadcast(fc), "co_fat_cidadao_pec")
            .join(F.broadcast(pr), "_cidadao")
            .join(F.broadcast(tempo), "co_dim_tempo")
            .join(F.broadcast(g), "grp")
            .where(F.col("dia").between(F.col("dum"), F.col("fim")))
            .drop("_cidadao", "grp", "fim"))


def _lista(spark: SparkSession, arquivo: str, coluna: str, regra: str) -> list[str]:
    valores = [r[coluna] for r in referencia(spark, arquivo).where(F.col("regra") == regra).collect()]
    if not valores:
        raise RuntimeError(f"{arquivo}.csv: nenhuma linha para a regra {regra!r}")
    return valores


def com_cbo(spark: SparkSession, df: DataFrame, coluna: str, regra: str) -> DataFrame:
    """Só as linhas cujo CBO (id de tb_dim_cbo em `coluna`) começa por um prefixo da regra de cbo.csv."""
    prefixos = _lista(spark, "cbo", "prefixo", regra)
    cbos = (staging(spark, "esus.tb_dim_cbo")
            .where(F.substring("nu_cbo", 1, 4).isin(prefixos))
            .select(F.col("co_seq_dim_cbo").alias("_cbo")))
    return df.join(F.broadcast(cbos), F.col(coluna) == F.col("_cbo"), "left_semi")


def com_equipe(spark: SparkSession, df: DataFrame, coluna: str, regra: str) -> DataFrame:
    """Só as linhas cuja equipe (id de tb_dim_equipe em `coluna`) é de um tipo da regra de tipo-equipe.csv."""
    tipos = _lista(spark, "tipo-equipe", "nu_ms", regra)
    de = staging(spark, "esus.tb_dim_equipe").select("co_seq_dim_equipe", "nu_ine")
    eq = staging(spark, "esus.tb_equipe").select("nu_ine", "tp_equipe")
    te = staging(spark, "esus.tb_tipo_equipe").select(F.col("co_seq_tipo_equipe").alias("tp_equipe"), "nu_ms")
    equipes = (de.join(eq, "nu_ine").join(te, "tp_equipe")
               .where(F.trim("nu_ms").isin(tipos))
               .select(F.col("co_seq_dim_equipe").alias("_equipe")).distinct())
    return df.join(F.broadcast(equipes), F.col(coluna) == F.col("_equipe"), "left_semi")


def presencial(coluna: str = "co_dim_tp_particip_cidadao") -> Column:
    return F.col(coluna).isin(*PARTICIPACAO_PRESENCIAL)


def unidade_por(df: DataFrame, chaves: list[str]) -> DataFrame:
    """Uma linha por `chaves` com a unidade (co_dim_unidade) do registro que vence o desempate de 4.4.

    df precisa de `fonte` (FONTE_ATENDIMENTO ou FONTE_FICHA), `id_fato` e `co_dim_unidade`.
    Devolve só `chaves` + co_dim_unidade.
    """
    ordem = Window.partitionBy(*chaves).orderBy("fonte", "id_fato")
    return (df.withColumn("_n", F.row_number().over(ordem)).where("_n = 1")
            .select(*chaves, "co_dim_unidade"))


def trimestre(dum: Column, dia: Column) -> Column:
    dias = F.datediff(dia, dum)
    return (F.when(dias <= FIM_TRIMESTRE_1, 1)
            .when(dias < INICIO_TRIMESTRE_3, 2)
            .otherwise(3))
