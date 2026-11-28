"""Etapa Gestação (especificação do ETL, 4.1), Gestante (4.2) e `desfecho` (5.5). Não vai para o DW.

1. Cópia escolhida: uma linha por co_unico_pre_natal; a do prontuário do cidadão ativo, senão a
   original (co_seq_pre_natal = co_unico_pre_natal). grp = co_prontuario_grupo do prontuário dela.
2. Fora: sem DUM; Desfecho anterior à DUM.
3. fim = menor entre o Desfecho e a DUM + 294.
4. Componentes: Gestações do mesmo grp com janelas [DUM, fim] sobrepostas, ligadas transitivamente.
   Todos os pares com DUMs a até 30 dias → fundido na de menor co_unico_pre_natal (DUM e atributos
   dela; Desfecho dela ou, sem ele, o mais antigo dos outros; fim recalculado). Senão, sai inteiro.
5. Período: fim ≥ 2022-01-01 (ADR 0004).

O resultado tem uma linha por Gestação carregada (8.399), com a Gestante (cidadão ativo do grp).
"""

from __future__ import annotations

from datetime import date

from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F
from pyspark.sql import Window
from pyspark.sql.types import BooleanType, LongType, StructField, StructType

from dw_prenatal.etl.condicoes import casa
from dw_prenatal.etl.spark import staging

# Parâmetros fixos (fim da seção 3 da especificação).
DURACAO_MAXIMA = 294
FUSAO_DIAS = 30
IG_PARTO = 154            # 22 semanas
ABORTO_APOS_FIM = 30
INICIO_PERIODO = date(2022, 1, 1)
# As datas do pré-natal são timestamptz; o dia é o do horário de Brasília, como no E-SUS.
FUSO = "America/Sao_Paulo"


def _dia(coluna: str) -> F.Column:
    return F.to_date(F.from_utc_timestamp(F.col(coluna), FUSO))


def _fim(dum: F.Column, des: F.Column) -> F.Column:
    # least() ignora nulos: sem Desfecho, fica a DUM + 294.
    return F.least(des, F.date_add(dum, DURACAO_MAXIMA))


def _copias_escolhidas(spark: SparkSession) -> DataFrame:
    pn = staging(spark, "esus.tb_pre_natal")
    pr = staging(spark, "esus.tb_prontuario")
    ci = staging(spark, "esus.tb_cidadao").select("co_seq_cidadao", "st_ativo")
    original = F.col("co_seq_pre_natal") == F.col("co_unico_pre_natal")
    escolha = Window.partitionBy("co_unico_pre_natal").orderBy(
        F.col("st_ativo").desc(), original.desc(), F.col("co_seq_pre_natal"))
    return (pn.join(pr, pn.co_prontuario == pr.co_seq_prontuario)
            .join(ci, pr.co_cidadao == ci.co_seq_cidadao)
            .withColumn("n", F.row_number().over(escolha)).where("n = 1")
            .select(F.col("co_unico_pre_natal").alias("u"), F.col("co_prontuario_grupo").alias("grp"),
                    _dia("dt_ultima_menstruacao").alias("dum"), _dia("dt_desfecho").alias("des"),
                    "st_gravidez_planejada", "st_alto_risco", "tp_gravidez"))


def _componentes(spark: SparkSession, validas: DataFrame) -> DataFrame:
    """(u, raiz, so_fusao) das Gestações que se sobrepõem a outra do mesmo grp.

    Os pares são poucos (centenas), então os componentes transitivos saem por union-find no driver.
    """
    a, b = validas.alias("a"), validas.alias("b")
    pares = (a.join(b, (F.col("a.grp") == F.col("b.grp")) & (F.col("a.u") < F.col("b.u"))
                    & (F.col("a.dum") <= F.col("b.fim")) & (F.col("b.dum") <= F.col("a.fim")))
             .select(F.col("a.u").alias("ua"), F.col("b.u").alias("ub"),
                     (F.abs(F.datediff("b.dum", "a.dum")) <= FUSAO_DIAS).alias("fundir"))
             .collect())

    pai: dict[int, int] = {}

    def raiz(x: int) -> int:
        while pai.setdefault(x, x) != x:
            pai[x] = pai[pai[x]]
            x = pai[x]
        return x

    for p in pares:
        ra, rb = raiz(p["ua"]), raiz(p["ub"])
        if ra != rb:
            pai[max(ra, rb)] = min(ra, rb)  # a raiz é sempre o menor co_unico_pre_natal
    so_fusao: dict[int, bool] = {}
    for p in pares:
        r = raiz(p["ua"])
        so_fusao[r] = so_fusao.get(r, True) and p["fundir"]

    linhas = [(u, raiz(u), so_fusao[raiz(u)]) for u in list(pai)]
    esquema = StructType([StructField("u", LongType()), StructField("raiz", LongType()),
                          StructField("so_fusao", BooleanType())])
    return spark.createDataFrame(linhas, esquema)


def _com_aborto(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """Marca `codigo_aborto`: problema de `aborto` em qualquer prontuário do grp, com data
    (dt_inicio_problema ou, nula, a do atendimento da evolução) entre a DUM e o fim + 30 dias."""
    prob = staging(spark, "esus.tb_problema")
    pr = staging(spark, "esus.tb_prontuario").select("co_seq_prontuario", "co_prontuario_grupo")
    evo = staging(spark, "esus.tb_problema_evolucao")
    ciap = staging(spark, "esus.tb_ciap").select("co_seq_ciap", F.col("co_ciap").alias("cod_ciap"))
    cid = staging(spark, "esus.tb_cid10").select(F.col("co_cid10").alias("id_cid10"), "nu_cid10")
    abortos = (prob.join(pr, prob.co_prontuario == pr.co_seq_prontuario)
               .join(evo, "co_unico_problema")
               .join(ciap, prob.co_ciap == ciap.co_seq_ciap, "left")
               .join(cid, prob.co_cid10 == cid.id_cid10, "left")
               .where(casa(spark, "aborto", F.col("cod_ciap"), F.col("nu_cid10")))
               .select(F.col("co_prontuario_grupo").alias("grp"),
                       F.coalesce("dt_inicio_problema", "dt_atendimento").alias("dt")))
    g = gestacoes.alias("g")
    com_codigo = (g.join(abortos.alias("x"), (F.col("x.grp") == F.col("g.grp"))
                         & F.col("x.dt").between(F.col("g.dum"), F.date_add(F.col("g.fim"), ABORTO_APOS_FIM)),
                         "left_semi")
                  .select("u").withColumn("codigo_aborto", F.lit(True)))
    return (gestacoes.join(com_codigo, "u", "left")
            .withColumn("codigo_aborto", F.coalesce("codigo_aborto", F.lit(False))))


def _desfecho(corte: date) -> F.Column:
    ig = F.datediff("des", "dum")
    return (F.when(F.col("des").isNotNull() & (ig >= IG_PARTO), "Parto")
            .when(F.col("codigo_aborto"), "Aborto")
            .when(F.col("des").isNotNull(), "Aborto")
            .when(F.date_add("dum", DURACAO_MAXIMA) > F.lit(corte), "Em curso")
            .otherwise("Não informado"))


def _gestantes(spark: SparkSession) -> DataFrame:
    """Gestante = cidadão ativo do grupo de prontuários: nascimento e escolaridade atual."""
    pr = staging(spark, "esus.tb_prontuario").select("co_prontuario_grupo", "co_cidadao")
    ci = (staging(spark, "esus.tb_cidadao").where("st_ativo = 1")
          .select("co_seq_cidadao", "dt_nascimento", "co_escolaridade"))
    return (pr.join(ci, pr.co_cidadao == ci.co_seq_cidadao)
            .select(F.col("co_prontuario_grupo").alias("grp"), F.col("co_seq_cidadao").alias("cidadao"),
                    "dt_nascimento", "co_escolaridade")
            .dropDuplicates(["grp"]))


def construir(spark: SparkSession, corte: date) -> DataFrame:
    """Uma linha por Gestação: idGestacao, grp, dum, des, fim, atributos da cópia, desfecho e Gestante."""
    g = _copias_escolhidas(spark)
    validas = (g.where(F.col("dum").isNotNull() & (F.col("des").isNull() | (F.col("des") >= F.col("dum"))))
               .withColumn("fim", _fim(F.col("dum"), F.col("des")))
               .cache())

    comp = _componentes(spark, validas)
    f = validas.join(comp, "u", "left")
    # Desfecho mais antigo do componente, para a raiz que não tem o próprio.
    des_componente = (f.where(F.col("raiz").isNotNull()).groupBy(F.col("raiz").alias("u"))
                      .agg(F.min("des").alias("des_comp")))
    gestacoes = (f.where(F.col("raiz").isNull() | ((F.col("raiz") == F.col("u")) & F.col("so_fusao")))
                 .join(des_componente, "u", "left")
                 .withColumn("des", F.coalesce("des", "des_comp"))
                 .withColumn("fim", _fim(F.col("dum"), F.col("des")))
                 .where(F.col("fim") >= F.lit(INICIO_PERIODO))
                 .select("u", "grp", "dum", "des", "fim",
                         "st_gravidez_planejada", "st_alto_risco", "tp_gravidez"))

    gestacoes = (_com_aborto(spark, gestacoes)
                 .withColumn("desfecho", _desfecho(corte))
                 .join(_gestantes(spark), "grp", "left")
                 .withColumnRenamed("u", "idGestacao")
                 .cache())
    validas.unpersist()
    return gestacoes
