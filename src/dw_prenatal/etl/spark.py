"""SparkSession local com o driver JDBC do Postgres.

Na imagem Docker o jar vem baixado no build (SPARK_JDBC_JAR). Fora dela, o Spark baixa o
driver do Maven na primeira execução (spark.jars.packages) e o guarda no cache do Ivy.
"""

from __future__ import annotations

import os

from pyspark.sql import SparkSession

PG_JDBC = "org.postgresql:postgresql:42.7.15"


def sessao(nome: str = "dw_prenatal") -> SparkSession:
    b = SparkSession.builder.master("local[*]").appName(nome).config("spark.sql.session.timeZone", "UTC")
    jar = os.environ.get("SPARK_JDBC_JAR")
    if jar and os.path.isfile(jar):
        b = b.config("spark.jars", jar)
    else:
        b = b.config("spark.jars.packages", PG_JDBC)
    return b.getOrCreate()
