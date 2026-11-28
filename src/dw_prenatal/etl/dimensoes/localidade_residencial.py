"""4.2 Residência da Gestação e 5.3 Localidade Residencial.

Residência: a última linha de ta_cidadao da Gestante com co_tipo_auditoria I/U e
dt_auditoria::date ≤ Data de referência (desempate pelo maior co_seq_tacidadao); sem ela, o
tb_cidadao atual. Bairro, CEP e município saem da mesma linha.

Ordem das regras: (1) município não nulo e fora de São Carlos e dos distritos → bairro = regiao =
"Outro município"; (2 a 4) grafia, de-para e região por CEP de distrito (etl/bairros.py).
cidade/estado/pais: município da linha (nulo ou distrito → São Carlos) → tb_localidade → tb_uf →
tb_pais, nomes formatados; sem par → "Não informado".

Hierarquia bairro ≤ regiao ≤ cidade ≤ estado ≤ pais, cep descritivo. Membros: as combinações das
Gestações carregadas, com lugarKey por row_number() sobre (pais, estado, cidade, regiao, bairro, cep),
mais o membro 0.
"""

from __future__ import annotations

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl import bairros, lugar
from dw_prenatal.etl.spark import staging

TABELA = "dw.dim_localidade_residencial"
ATRIBUTOS = ["cep", "bairro", "regiao", "cidade", "estado", "pais"]
COLUNAS = ["lugarKey", *ATRIBUTOS]
ORDEM = ["pais", "estado", "cidade", "regiao", "bairro", "cep"]
NAO_INFORMADO = bairros.NAO_INFORMADO
OUTRO_MUNICIPIO = "Outro município"
ENDERECO = ["no_bairro", "ds_cep", "co_localidade_endereco"]


def _linha_da_residencia(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """idGestacao + no_bairro, ds_cep, co_localidade_endereco da linha da Residência (4.2)."""
    g = gestacoes.select("idGestacao", "cidadao", "fim")
    ta = (staging(spark, "esus.ta_cidadao")
          .where(F.trim("co_tipo_auditoria").isin("I", "U"))
          .select("co_seq_tacidadao", F.col("co_seq_cidadao").alias("cidadao"), "dt_auditoria", *ENDERECO))
    ultima = Window.partitionBy("idGestacao").orderBy(F.col("dt_auditoria").desc(),
                                                       F.col("co_seq_tacidadao").desc())
    auditoria = (g.join(ta, "cidadao")
                 .where(F.to_date("dt_auditoria") <= F.col("fim"))
                 .withColumn("n", F.row_number().over(ultima)).where("n = 1")
                 .select("idGestacao", *ENDERECO))
    atual = (g.join(auditoria, "idGestacao", "left_anti")
             .join(staging(spark, "esus.tb_cidadao").select(F.col("co_seq_cidadao").alias("cidadao"), *ENDERECO),
                   "cidadao")
             .select("idGestacao", *ENDERECO))
    return auditoria.unionByName(atual)


def residencias(spark: SparkSession, gestacoes: DataFrame) -> DataFrame:
    """Uma linha por Gestação com Residência: idGestacao, os atributos da dimensão e
    `grafia_sem_de_para` (para a conferência)."""
    r = _linha_da_residencia(spark, gestacoes)
    loc = F.col("co_localidade_endereco")
    outro = loc.isNotNull() & ~loc.isin(lugar.SAO_CARLOS, *lugar.DISTRITOS)
    r = (r.withColumn("_outro", outro)
         .withColumn("_co_cidade", F.when(loc.isNull() | loc.isin(*lugar.DISTRITOS), F.lit(lugar.SAO_CARLOS))
                     .otherwise(loc)))
    r = bairros.aplicar(spark, r, F.col("no_bairro"), F.col("ds_cep"))
    r = (r.withColumn("bairro", F.when(F.col("_outro"), OUTRO_MUNICIPIO).otherwise(F.col("bairro")))
         .withColumn("regiao", F.when(F.col("_outro"), OUTRO_MUNICIPIO).otherwise(F.col("regiao")))
         .withColumn("grafia_sem_de_para", F.when(~F.col("_outro"), F.col("grafia_sem_de_para")))
         .withColumn("cep", F.coalesce(bairros.so_digitos(F.col("ds_cep")), F.lit(NAO_INFORMADO))))
    m = lugar.municipios(spark).select(F.col("co_localidade").alias("_co_cidade"), "cidade", "estado", "pais")
    r = r.join(F.broadcast(m), "_co_cidade", "left")
    for c in ("cidade", "estado", "pais"):
        r = r.withColumn(c, F.coalesce(F.col(c), F.lit(NAO_INFORMADO)))
    return r.select("idGestacao", *ATRIBUTOS, "grafia_sem_de_para")


def construir(spark: SparkSession, residencias: DataFrame) -> DataFrame:
    zero = spark.createDataFrame([(0, *[NAO_INFORMADO] * len(ATRIBUTOS))], COLUNAS)
    todos_ni = F.lit(True)
    for c in ATRIBUTOS:
        todos_ni = todos_ni & (F.col(c) == NAO_INFORMADO)
    membros = (residencias.select(*ATRIBUTOS).distinct().where(~todos_ni)
               .withColumn("lugarKey", F.row_number().over(Window.orderBy(*ORDEM)))
               .select(*COLUNAS))
    return zero.unionByName(membros).cache()


def chave(residencias: DataFrame, dim: DataFrame) -> DataFrame:
    """idGestacao, lugarKey das Gestações com Residência (as demais ficam com 0 no fato)."""
    return residencias.join(F.broadcast(dim), ATRIBUTOS, "left").select(
        "idGestacao", F.coalesce("lugarKey", F.lit(0)).alias("lugarKey"))


def grafias_sem_de_para(residencias: DataFrame) -> list[str]:
    """Grafias ausentes do de-para, com o número de Gestações, para dw.conferencia."""
    linhas = (residencias.where(F.col("grafia_sem_de_para").isNotNull())
              .groupBy("grafia_sem_de_para").count().orderBy(F.col("count").desc(), "grafia_sem_de_para")
              .collect())
    return [f"{r['grafia_sem_de_para']} ({r['count']} Gestações)" for r in linhas]
