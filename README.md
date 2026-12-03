# DW de Pré-natal

Data Warehouse sobre a qualidade do pré-natal das gestantes atendidas pelo SUS em São Carlos (SP), a partir do E-SUS APS, do CNES e da Região Cidadã.

O DW mede o indicador C3 do cofinanciamento federal da APS ("Cuidado na gestação e puerpério"). Cada Gestação recebe as boas práticas da Nota Metodológica: 1ª consulta até 12 semanas (A), 7 ou mais consultas (B), exames de sífilis, HIV e hepatites B e C no 1º trimestre (G), sífilis e HIV no 3º trimestre (H) e atendimento de saúde bucal (K), e a pontuação C3 que sai delas. Os fatos são dois: FatoAcompanhamento (uma linha por Gestação) e FatoProcedimento (uma linha por consulta, atividade bucal ou exame).

O código SQL das consultas elaboradas pelo grupo está em `sql/consultas/`, o esquema do DW está em `sql/dw/` e os scripts para população do DW está em `src/dw_prenatal/etl/`

## Stack e estrutura

Python 3.12 com [uv](https://docs.astral.sh/uv/), PySpark 4.0, Postgres 16 e Docker Compose. O Postgres guarda dois bancos: `staging` (cópia bruta e pseudonimizada das fontes) e `dw` (o modelo dimensional).

```mermaid
flowchart LR
    esus[(E-SUS APS<br/>VM, só leitura)] -- staging-extract --> stg
    drive[/dump no Drive/] -- staging-restore --> stg
    cnes[/data/cnes/*.csv/] -- staging-seed --> stg
    reg[/data/regiao-cidada/bairros.csv/] -- staging-seed --> stg
    stg[(banco staging<br/>esus · cnes · regiao)] -- dw-load<br/>PySpark --> dw[(banco dw<br/>dimensões, fatos e<br/>dw.conferencia)]
    ref[/data/referencia/*.csv<br/>regras e valores esperados/] --> dw
    stg -- staging-dump --> drive
```

| Caminho | O que tem |
|---|---|
| `sql/extracao/` | um SELECT por tabela do E-SUS copiada para o Staging |
| `sql/dw/` | DDL do esquema `dw` |
| `sql/profiling/` | consultas de profiling usadas nos relatórios de `docs/profiling/` |
| `src/dw_prenatal/staging/` | `staging-extract`, `staging-seed`, `staging-dump`, `staging-restore` |
| `src/dw_prenatal/etl/` | o `dw-load`: regras, dimensões (`dimensoes/`), fatos (`fatos/`) e a conferência |
| `data/referencia/` | tabelas de regra (CBO, SIGTAP, de-para de bairros etc.) e `esperado.csv` |
| `data/cnes/`, `data/regiao-cidada/` | recorte do CNES de São Carlos e bairros da Região Cidadã |
| `docs/` | [especificação do ETL](docs/especificacao-etl.md), [ADRs](docs/adr/), [profiling](docs/profiling/) e [mudanças no relatório](docs/mudancas-no-relatorio-entrega-1.md) |

Só quem tem acesso à VM roda o `staging-extract`. Os outros recebem o Staging pronto como dump ([ADR 0009](docs/adr/0009-staging-pseudonimizado-e-distribuido-por-dump.md)). Todas as regras rodam no `dw-load`, sobre o Staging bruto ([ADR 0008](docs/adr/0008-regras-no-pyspark-sobre-staging-bruto.md)).

## Passo a passo: do dump ao DW

Precisa só de Docker com o Compose. Leva uns 5 minutos, quase tudo no `dw-load`.

1. Clone o repositório e crie o `.env` (os valores padrão servem; as variáveis `ESUS_*` só importam para quem acessa a VM):

   ```sh
   cp .env.example .env
   ```

2. Baixe o dump mais recente (`staging-<data de corte>-<data da extração>.dump`) da pasta privada do grupo no Google Drive e coloque em `dumps/` na raiz do repositório. A pasta é ignorada pelo git, e o dump nunca deve ser versionado.

3. Suba o Postgres, restaure o Staging, carregue o CNES e a Região Cidadã e gere o DW:

   ```sh
   docker compose up -d postgres
   docker compose run --rm app staging-restore dumps/staging-2026-05-12-2026-11-27.dump
   docker compose run --rm app staging-seed
   docker compose run --rm app dw-load
   ```

   O `staging-restore` apaga o banco `staging` antes de restaurar. A primeira execução também constrói a imagem.

4. Confira a última linha do `dw-load`:

   ```
   conferência: 28 de 28 métricas batem; 0 aviso(s) sem valor esperado; 0 divergência(s) em dw.conferencia
   ```

   Se houver divergência, ela aparece no terminal e fica em `dw.conferencia`. Os valores esperados estão na [seção 7 da especificação](docs/especificacao-etl.md#7-conferência-esperadocsv--dwconferencia).

5. Para consultar o DW, use `docker compose exec postgres psql -U dw_prenatal -d dw` ou qualquer cliente em `localhost:5433` (usuário e senha `dw_prenatal`, banco `dw`).

Para recomeçar do zero, `docker compose down -v` apaga o volume com os dois bancos. Depois é só repetir o passo 3.

## Interface de consultas

A interface em React e TypeScript permite filtrar as cinco consultas analíticas, comparar resultados em tabelas e gráficos e visualizar o [SQL de cada consulta](interface/sql/). Ela usa o DW carregado pelo ETL e lê a configuração de conexão do `.env` da raiz. Por padrão, acessa o banco `dw` em `localhost:5433`.

Com Node.js 18 ou superior, execute a partir da raiz do projeto:

```sh
cd interface
npm ci
npm run dev
```

Abra [localhost:6001](http://localhost:6001).

## Gráficos

As consultas do relatório estão em [`sql/consultas/`](sql/consultas/). Com o DW carregado, `uv run --group graficos python graficos.py` gera as imagens em `data/graficos/`. Para gerar só algumas, passe os números (ex.: `graficos.py 1 4`).

## Comandos

Rodam com `docker compose run --rm app <comando>` ou, fora do Docker, `uv run <comando>` (exige Java 17 ou 21 para o Spark e `pg_restore` 16 para o restore).

| Comando | O que faz |
|---|---|
| `staging-restore <arquivo>` | recria o banco `staging` a partir de um dump |
| `staging-seed` | CSVs do CNES e da Região Cidadã → `staging.cnes` e `staging.regiao` |
| `dw-load` | Staging + `data/referencia/` → banco `dw`, recriado a cada execução, com a conferência no fim |
| `staging-extract [prefixo ...]` | E-SUS → `staging.esus` (precisa da VM; ~12 min). Com prefixos (ex.: `07`), roda só esses arquivos |
| `staging-dump [--out arquivo]` | gera o dump do `staging` em `dumps/`; o envio para o Drive é manual |
| `esus-query` | SQL somente leitura no E-SUS (precisa da VM); recusa colunas de identificação pessoal |
| `cnes-recorte [AAAAMM]` | gera o recorte de São Carlos do CNES em `data/cnes/` |
