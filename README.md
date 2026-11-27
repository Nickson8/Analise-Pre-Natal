# DW de Pré-natal

ETL do Data Warehouse de pré-natal a partir do E-SUS APS, do CNES e da Região Cidadã.

## Acesso ao E-SUS

Configuração: copie `.env.example` para `.env` e preencha as credenciais do role somente leitura.

Localmente (requer [uv](https://docs.astral.sh/uv/)):

```sh
uv sync
uv run esus-query sql/profiling/00-conexao.sql
uv run esus-query -c "select count(*) as n from tb_pre_natal"
uv run esus-query sql/profiling/NN-tema.sql -p data_corte=2026-01-31 --format csv --out docs/profiling/NN-tema.csv
```

Em Docker:

```sh
docker compose run --rm app esus-query sql/profiling/00-conexao.sql
```

A CLI recusa resultados com colunas de identificação pessoal (nome, CPF, CNS, telefone, e-mail, logradouro). Consultas de profiling retornam só agregados.

## Postgres local (Staging e DW)

O `docker-compose.yml` tem um serviço `postgres:16` com dois bancos: `staging` (esquemas `esus`, `cnes`, `regiao`) e `dw`. Eles são criados por `docker/postgres/init/01-bancos.sh` na primeira subida do volume `pgdata`.

```sh
docker compose up -d postgres
docker compose exec postgres psql -U dw_prenatal -d staging -c '\dn'
```

As variáveis `PG_*`, `STAGING_DB` e `DW_DB` estão no `.env.example`. Os valores padrão já funcionam: fora do compose, o banco fica em `localhost:5433`, e dentro do compose o serviço `app` usa `postgres:5432`. Para recriar os bancos do zero, rode `docker compose down -v`, que apaga o volume.

## Spark

O PySpark 4.0 roda em modo `local[*]` com Java 17, que já vem na imagem. A sessão do projeto fica em `dw_prenatal.etl.spark.sessao()` e as credenciais JDBC em `dw_prenatal.pg.jdbc("staging" | "dw")`. Na imagem, o driver JDBC do Postgres é baixado no build. Fora dela, o Spark baixa o driver do Maven na primeira execução, e isso exige Java 17 ou 21 instalado.

```sh
docker compose run --rm app python -c "from dw_prenatal.etl.spark import sessao; sessao().range(3).show()"
```

## Comandos

| Comando | O que faz |
|---|---|
| `esus-query` | SQL somente leitura no E-SUS (acima) |
| `cnes-recorte [AAAAMM] [saída]` | gera o recorte de São Carlos do CNES em `data/cnes/`. Usa `data/cnes/raw/<AAAAMM>/` se existir; senão, ou com `--ftp`, baixa do FTP do DATASUS |
| `staging-extract [arquivo ...]` | E-SUS → `staging.esus` e tabela `meta` (precisa da VM). Sem argumentos, roda todos os `sql/extracao/*.sql` em ordem; com prefixos (ex.: `07`), só esses |
| `staging-seed` | CSVs do CNES e da Região Cidadã → `staging.cnes` e `staging.regiao` |
| `staging-dump` / `staging-restore` | `pg_dump -Fc` do Staging e restauração |
| `dw-load` | Staging + `data/referencia/` → banco `dw` (PySpark) |

O `staging-dump`/`staging-restore` e o `dw-load` ainda são stubs. O `staging-extract` leva cerca de 12 min e recria cada tabela a cada execução. Os arquivos 30 a 35 (fase 2) leem os ids de `staging.esus.tb_fat_cidadao_pec`, então o `05` precisa ter rodado antes. O `staging-seed` recria as tabelas a cada execução e lê os CSVs a partir da raiz do repositório. Todos rodam com `uv run <comando>` ou `docker compose run --rm app <comando>`.
