"""SparkSession local com o driver JDBC do Postgres, e leitura das fontes do dw-load.

Na imagem Docker o jar vem baixado no build (SPARK_JDBC_JAR). Fora dela, o Spark baixa o
driver do Maven na primeira execução (spark.jars.packages) e o guarda no cache do Ivy.

O dw-load só lê o Staging (por JDBC) e data/referencia/*.csv (especificação do ETL, seção 1).
Os caminhos são relativos à raiz do repositório.
"""

from __future__ import annotations

import os
from datetime import date
from pathlib import Path

from pyspark.sql import DataFrame, SparkSession

from dw_prenatal import pg

PG_JDBC = "org.postgresql:postgresql:42.7.15"
REFERENCIA = Path("data/referencia")


def sessao(nome: str = "dw_prenatal") -> SparkSession:
    b = (SparkSession.builder.master("local[*]").appName(nome)
         .config("spark.sql.session.timeZone", "UTC")
         .config("spark.ui.showConsoleProgress", "false"))
    jar = os.environ.get("SPARK_JDBC_JAR")
    if jar and os.path.isfile(jar):
        b = b.config("spark.jars", jar)
    else:
        b = b.config("spark.jars.packages", PG_JDBC)
    spark = b.getOrCreate()
    spark.sparkContext.setLogLevel("WARN")
    # As chaves artificiais são row_number() sem partição sobre dimensões pequenas, de propósito;
    # o aviso de "No Partition Defined" sairia uma vez por dimensão a cada execução.
    jvm = spark.sparkContext._jvm
    jvm.org.apache.logging.log4j.core.config.Configurator.setLevel(
        "org.apache.spark.sql.execution.window.WindowExec", jvm.org.apache.logging.log4j.Level.ERROR)
    return spark


def staging(spark: SparkSession, tabela: str) -> DataFrame:
    """Uma tabela do banco staging, ex.: "esus.tb_pre_natal", "cnes.estabelecimentos", "meta"."""
    url, props = pg.jdbc("staging")
    return spark.read.jdbc(url, tabela, properties=props)


def referencia(spark: SparkSession, nome: str) -> DataFrame:
    """data/referencia/<nome>.csv, com todas as colunas como texto (códigos com zeros à esquerda)."""
    arquivo = REFERENCIA / f"{nome}.csv"
    if not arquivo.is_file():
        raise FileNotFoundError(f"tabela de regra ausente: {arquivo}")
    return (spark.read.option("header", True).option("encoding", "UTF-8")
            .option("inferSchema", False).csv(str(arquivo.resolve())))


def data_corte(spark: SparkSession) -> date:
    """Data de corte gravada pelo staging-extract em staging.meta (ADR 0001)."""
    linhas = staging(spark, "meta").select("data_corte").collect()
    if len(linhas) != 1:
        raise RuntimeError(f"staging.meta deveria ter 1 linha, tem {len(linhas)}: rode o staging-extract")
    return linhas[0]["data_corte"]
