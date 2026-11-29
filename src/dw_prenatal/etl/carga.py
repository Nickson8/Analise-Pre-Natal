"""dw-load: Staging + data/referencia/ → banco dw (PySpark).

Carga completa a cada execução (especificação do ETL, seção 1): recria o esquema dw pelo DDL
de sql/dw/, grava as dimensões e depois os fatos por JDBC em modo append e, no fim, roda a
conferência (seção 7). Divergências da conferência não fazem a carga falhar.
Os caminhos são relativos à raiz do repositório (rode a partir dela).
"""

from __future__ import annotations

import sys
import time
from pathlib import Path

from pyspark.sql import DataFrame
from pyspark.sql import functions as F

from dw_prenatal import pg
from dw_prenatal.etl import bairros, conferencia, consultas, exames, gestacao, saude_bucal
from dw_prenatal.etl.dimensoes import (caracteristicas_gestacao, data, escolaridade, faixa_etaria,
                                       localidade_residencial, tipo_procedimento, unidade)
from dw_prenatal.etl.fatos import acompanhamento, procedimento
from dw_prenatal.etl.spark import data_corte, sessao

DDL = Path("sql/dw")


def recriar_esquema() -> None:
    arquivos = sorted(DDL.glob("*.sql"))
    if not arquivos:
        raise FileNotFoundError(f"nenhum DDL em {DDL}")
    with pg.connect("dw") as conn, conn.cursor() as cur:
        for arquivo in arquivos:
            cur.execute(arquivo.read_text(encoding="utf-8"))
    print(f"esquema dw recriado ({', '.join(a.name for a in arquivos)})", flush=True)


def gravar(df: DataFrame, tabela: str) -> int:
    """Append por JDBC numa tabela já criada pelo DDL. As colunas do DataFrame têm os nomes do
    modelo (dataKey...); no Postgres eles estão em minúsculas, então vão em minúsculas."""
    url, props = pg.jdbc("dw")
    props = props | {"reWriteBatchedInserts": "true"}
    df = df.toDF(*[c.lower() for c in df.columns])
    t = time.monotonic()
    df.write.option("batchsize", 10_000).jdbc(url, tabela, mode="append", properties=props)
    with pg.connect("dw") as conn, conn.cursor() as cur:
        cur.execute(f"SELECT count(*) FROM {tabela}")
        n = cur.fetchone()[0]
    print(f"{tabela}: {n} linhas em {time.monotonic() - t:.1f} s", flush=True)
    return n


def main() -> int:
    inicio = time.monotonic()
    try:
        spark = sessao("dw-load")
        corte = data_corte(spark)
        print(f"data de corte: {corte}", flush=True)
        recriar_esquema()

        gestacoes = gestacao.construir(spark, corte)
        print(f"gestações: {gestacoes.count()}", flush=True)
        dim_data = data.construir(spark, gestacoes).cache()
        residencias = localidade_residencial.residencias(spark, gestacoes).cache()
        dim_lugar = localidade_residencial.construir(spark, residencias)
        lugares = localidade_residencial.chave(residencias, dim_lugar).cache()
        dim_tipo = tipo_procedimento.construir(spark)

        # Procedimentos: cada tipo entrega as linhas (fatos/procedimento.py). A Unidade recebe as
        # unidades de todas elas (a da primeira consulta é uma das consultas).
        linhas = procedimento.unir(consultas.construir(spark, gestacoes),
                                   saude_bucal.construir(spark, gestacoes),
                                   exames.construir(spark, gestacoes, dim_tipo)).cache()
        print(f"procedimentos: {linhas.count()}", flush=True)
        consultas_gestacao = consultas.por_gestacao(linhas.where(F.col("tipo") == tipo_procedimento.CONSULTA))
        bucal_gestacao = saude_bucal.por_gestacao(linhas.where(F.col("tipo") == tipo_procedimento.SAUDE_BUCAL))
        exames_gestacao = exames.por_gestacao(linhas, dim_tipo)
        dim_unidade = unidade.construir(spark, linhas)
        unidades = unidade.chave(spark, dim_unidade).cache()

        # Dimensões, depois fatos (as FKs exigem essa ordem).
        dimensoes = [
            (data.TABELA, dim_data),
            (escolaridade.TABELA, escolaridade.construir(spark)),
            (caracteristicas_gestacao.TABELA, caracteristicas_gestacao.construir(spark)),
            (faixa_etaria.TABELA, faixa_etaria.construir(spark)),
            (tipo_procedimento.TABELA, dim_tipo),
            (localidade_residencial.TABELA, dim_lugar),
            (unidade.TABELA, dim_unidade.select(*unidade.COLUNAS)),
        ]
        for tabela, df in dimensoes:
            gravar(df, tabela)

        gravar(acompanhamento.construir(spark, gestacoes, dim_data, lugares, consultas_gestacao, bucal_gestacao,
                                        exames_gestacao, unidades),
               acompanhamento.TABELA)
        gravar(procedimento.construir(linhas, dim_data, dim_tipo, unidades, lugares), procedimento.TABELA)

        conferencia.conferir({
            "bairro_sem_de_para": localidade_residencial.grafias_sem_de_para(residencias),
            "bairro_unidade_sem_de_para": unidade.grafias_sem_de_para(dim_unidade),
            "de_para_regiao_sem_evidencia": bairros.regioes_sem_evidencia(spark),
        })
    except Exception as e:  # noqa: BLE001 - erros do Spark, do banco e de configuração
        print(f"dw-load: erro: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    print(f"dw-load: concluído em {time.monotonic() - inicio:.0f} s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
