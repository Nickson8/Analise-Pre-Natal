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
| `staging-dump [--out arquivo]` | `pg_dump -Fc` do banco `staging` em `dumps/staging-<data de corte>-<data da extração>.dump` |
| `staging-restore <arquivo>` | apaga e recria o banco `staging` a partir de um dump |
| `dw-load` | Staging + `data/referencia/` → banco `dw` (PySpark) |

O `dw-load` recria o esquema `dw` a cada execução (DDL em `sql/dw/`), grava as dimensões e depois os fatos e termina com a conferência: compara o DW com `data/referencia/esperado.csv` e grava cada divergência em `dw.conferencia`, com aviso no terminal, sem falhar. Por enquanto carrega as Gestações (FatoAcompanhamento) e as dimensões Data, Escolaridade, Características da Gestação, Faixa Etária, Tipo de Procedimento, Localidade Residencial e Unidade, as Consultas de pré-natal (FatoProcedimento, `qtdConsultas`, `cumpreA`, `cumpreB`) e as Atividades em saúde bucal (FatoProcedimento, `cumpreK`); os exames ainda não entram. As métricas que dependem dessas partes aparecem como divergência.

O `staging-extract` leva cerca de 12 min e recria cada tabela a cada execução. Os arquivos 30 a 35 (fase 2) leem os ids de `staging.esus.tb_fat_cidadao_pec`, então o `05` precisa ter rodado antes. O `staging-seed` recria as tabelas a cada execução e lê os CSVs a partir da raiz do repositório. Todos rodam com `uv run <comando>` ou `docker compose run --rm app <comando>`.

## Staging para os colegas

Só quem tem acesso à VM roda o `staging-extract`. Os outros integrantes recebem o Staging como dump, na pasta privada do grupo no Google Drive ([ADR 0009](docs/adr/0009-staging-pseudonimizado-e-distribuido-por-dump.md)). O dump nunca vai para o git: a pasta `dumps/` é ignorada.

1. Baixe o `staging-<data de corte>-<data da extração>.dump` mais recente do Drive para a pasta `dumps/` do repositório.
2. Suba o Postgres e restaure. O `staging-restore` apaga o banco `staging` atual antes de restaurar.
3. Recarregue o CNES e a Região Cidadã a partir dos CSVs do repositório, que podem ser mais novos que os do dump, e gere o DW.

```sh
docker compose up -d postgres
docker compose run --rm app staging-restore dumps/staging-2026-05-12-2026-11-27.dump
docker compose run --rm app staging-seed
docker compose run --rm app dw-load
```

Os dois comandos imprimem a contagem de linhas de cada tabela, para conferir a cópia com a origem. Fora do Docker (`uv run staging-restore ...`), é preciso ter `pg_restore` 16 ou mais novo no PATH (pacote `postgresql-client-16`). Na imagem ele já vem instalado.

Para gerar um dump novo depois de uma extração: `uv run staging-dump`, depois envie o arquivo para o Drive à mão.
