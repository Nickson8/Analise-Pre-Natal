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
