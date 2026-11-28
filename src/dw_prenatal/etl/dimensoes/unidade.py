"""5.4 Unidade: unidades referenciadas pelos Procedimentos, casadas com o CNES pela competência do Staging.

- codigoCNES: tb_dim_unidade_saude.nu_cnes, só dígitos, lpad 7 (sem dígitos → membro 0).
- nome: tb_unidade_saude.no_unidade_saude casada por CNES (sem par: o nome de tb_dim_unidade_saude).
- tipoUnidade: nome começa com "UBS" → "UBS"; "USF" → "USF"; senão a descrição do TP_UNIDADE do CNES
  (cnes.tipos_unidade) em forma legível; sem par no CNES → "Não informado".
- nivelAtencao: UBS, USF ou tipo CNES 01/02 → "Atenção primária"; demais → "Atenção especializada";
  tipo "Não informado" → "Não informado".
- cepUnidade, ruaUnidade, numeroUnidade: CO_CEP, NO_LOGRADOURO, NU_ENDERECO (vazio → "S/N").
- bairroUnidade, regiaoUnidade: NO_BAIRRO e CO_CEP pelo de-para de bairros (etl/bairros.py, regras 2 a 4).
- cidadeUnidade, estadoUnidade, paisUnidade: CO_MUNICIPIO_GESTOR = left(tb_localidade.co_ibge, 6), depois
  tb_uf e tb_pais (etl/lugar.py).
Sem par no CNES: os atributos do CNES ficam "Não informado".

unidadeKey = row_number() por codigoCNES; 0 = "Não informado". Hierarquias: bairroUnidade ≤
regiaoUnidade ≤ cidadeUnidade ≤ estadoUnidade ≤ paisUnidade; tipoUnidade ≤ nivelAtencao.
"""

from __future__ import annotations

from pyspark.sql import Column, DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from dw_prenatal.etl import bairros, lugar
from dw_prenatal.etl.spark import staging

TABELA = "dw.dim_unidade"
COLUNAS = ["unidadeKey", "codigoCNES", "nome", "tipoUnidade", "nivelAtencao", "cepUnidade", "ruaUnidade",
           "numeroUnidade", "bairroUnidade", "regiaoUnidade", "cidadeUnidade", "estadoUnidade", "paisUnidade"]
NAO_INFORMADO = bairros.NAO_INFORMADO
PREFIXOS_NOME = ("UBS", "USF")
TIPOS_CNES_PRIMARIA = ("01", "02")   # posto de saúde; centro de saúde/unidade básica
PRIMARIA = "Atenção primária"
ESPECIALIZADA = "Atenção especializada"


def _cnes(codigo: Column) -> Column:
    """Só dígitos, lpad 7; sem dígitos → nulo."""
    return F.lpad(bairros.so_digitos(codigo), 7, "0")


def _legivel(descricao: Column) -> Column:
    """"CLINICA/CENTRO DE ESPECIALIDADE" → "Clinica/Centro de especialidade": minúsculas, com a primeira
    letra e a seguinte a cada barra em maiúscula. (O CNES vem sem acentos.)"""
    minusc = F.lower(F.trim(descricao))
    partes = F.split(minusc, "/")
    maiuscula = lambda p: F.concat(F.upper(F.substring(p, 1, 1)), F.substring(p, 2, 10_000))  # noqa: E731
    return F.array_join(F.transform(partes, maiuscula), "/")


def _com_cnes(spark: SparkSession, unidades: DataFrame) -> DataFrame:
    """unidades (codigoCNES, nome) + colunas do CNES; sem par → nulas."""
    est = staging(spark, "cnes.estabelecimentos").select(
        _cnes(F.col("co_cnes")).alias("codigoCNES"), "tp_unidade", "co_cep", "no_logradouro", "nu_endereco",
        "no_bairro", "co_municipio_gestor")
    tipos = staging(spark, "cnes.tipos_unidade").select(
        F.col("co_tipo_unidade").alias("tp_unidade"), "ds_tipo_unidade")
    municipios = lugar.municipios(spark).where(F.col("co_ibge").isNotNull()).select(
        F.substring("co_ibge", 1, 6).alias("co_municipio_gestor"),
        F.col("cidade").alias("cidadeUnidade"), F.col("estado").alias("estadoUnidade"),
        F.col("pais").alias("paisUnidade"))
    return (unidades.join(est, "codigoCNES", "left")
            .join(F.broadcast(tipos), "tp_unidade", "left")
            .join(F.broadcast(municipios), "co_municipio_gestor", "left"))


def _atributos(spark: SparkSession, u: DataFrame) -> DataFrame:
    sem_par = F.col("tp_unidade").isNull()
    nome = F.upper(F.trim("nome"))
    tipo = (F.when(nome.startswith("UBS"), "UBS").when(nome.startswith("USF"), "USF")
            .when(~sem_par, _legivel(F.col("ds_tipo_unidade"))))
    u = u.withColumn("tipoUnidade", F.coalesce(tipo, F.lit(NAO_INFORMADO)))
    primaria = F.col("tipoUnidade").isin(*PREFIXOS_NOME) | F.col("tp_unidade").isin(*TIPOS_CNES_PRIMARIA)
    u = u.withColumn("nivelAtencao", F.when(F.col("tipoUnidade") == NAO_INFORMADO, NAO_INFORMADO)
                     .when(primaria, PRIMARIA).otherwise(ESPECIALIZADA))
    u = bairros.aplicar(spark, u, F.col("no_bairro"), F.col("co_cep"))
    numero = F.trim("nu_endereco")
    u = (u.withColumnRenamed("bairro", "bairroUnidade").withColumnRenamed("regiao", "regiaoUnidade")
         .withColumn("cepUnidade", F.col("co_cep"))
         .withColumn("ruaUnidade", F.col("no_logradouro"))
         .withColumn("numeroUnidade", F.when(~sem_par, F.coalesce(F.nullif(numero, F.lit("")), F.lit("S/N")))))
    for c in ("cepUnidade", "ruaUnidade", "numeroUnidade", "bairroUnidade", "regiaoUnidade",
              "cidadeUnidade", "estadoUnidade", "paisUnidade"):
        u = u.withColumn(c, F.when(sem_par, NAO_INFORMADO).otherwise(F.coalesce(F.col(c), F.lit(NAO_INFORMADO))))
    return u.withColumn("grafia_sem_de_para", F.when(~sem_par, F.col("grafia_sem_de_para")))


def construir(spark: SparkSession, referenciadas: DataFrame) -> DataFrame:
    """referenciadas: coluna co_dim_unidade (ids de tb_dim_unidade_saude dos Procedimentos e da primeira
    consulta, com repetição). Devolve a dimensão (COLUNAS) + grafia_sem_de_para, com o membro 0."""
    ids = referenciadas.select("co_dim_unidade").where(F.col("co_dim_unidade").isNotNull()).distinct()
    dim_pec = staging(spark, "esus.tb_dim_unidade_saude").select(
        F.col("co_seq_dim_unidade_saude").alias("co_dim_unidade"), _cnes(F.col("nu_cnes")).alias("codigoCNES"),
        F.col("no_unidade_saude").alias("_nome_dim"))
    us = (staging(spark, "esus.tb_unidade_saude").select(_cnes(F.col("nu_cnes")).alias("codigoCNES"),
                                                          F.col("no_unidade_saude").alias("_nome_us"))
          .where(F.col("codigoCNES").isNotNull()).dropDuplicates(["codigoCNES"]))
    unidades = (ids.join(dim_pec, "co_dim_unidade").where(F.col("codigoCNES").isNotNull())
                .groupBy("codigoCNES").agg(F.min("_nome_dim").alias("_nome_dim"))
                .join(us, "codigoCNES", "left")
                .select("codigoCNES", F.coalesce("_nome_us", "_nome_dim").alias("nome")))
    dim = (_atributos(spark, _com_cnes(spark, unidades))
           .withColumn("unidadeKey", F.row_number().over(Window.orderBy("codigoCNES")))
           .select(*COLUNAS, "grafia_sem_de_para"))
    esquema = ", ".join(["unidadeKey int", *[f"{c} string" for c in COLUNAS[1:]], "grafia_sem_de_para string"])
    zero = spark.createDataFrame([(0, *[NAO_INFORMADO] * (len(COLUNAS) - 1), None)], esquema)
    return zero.unionByName(dim).cache()


def chave(spark: SparkSession, dim: DataFrame) -> DataFrame:
    """co_dim_unidade (id de tb_dim_unidade_saude) → unidadeKey, para todas as unidades da dimensão."""
    dim_pec = staging(spark, "esus.tb_dim_unidade_saude").select(
        F.col("co_seq_dim_unidade_saude").alias("co_dim_unidade"), _cnes(F.col("nu_cnes")).alias("codigoCNES"))
    return dim_pec.join(dim.select("codigoCNES", "unidadeKey").where("unidadeKey <> 0"), "codigoCNES").select(
        "co_dim_unidade", "unidadeKey")


def grafias_sem_de_para(dim: DataFrame) -> list[str]:
    """Bairros do CNES ausentes do de-para, para dw.conferencia."""
    return [f"{r['grafia_sem_de_para']} (unidade {r['codigoCNES']})"
            for r in dim.where(F.col("grafia_sem_de_para").isNotNull()).orderBy("codigoCNES").collect()]
