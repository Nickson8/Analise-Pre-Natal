# Especificação do ETL do DW de Pré-natal

Especificação fonte→alvo para implementar o ETL. Cobre cada atributo e fato do modelo da Entrega 1 (seção 1.7), já com as mudanças decididas ([mudanças no relatório](mudancas-no-relatorio-entrega-1.md)): de onde vem no Staging, qual regra transforma, como tratar ausentes e qual qualidade foi medida. Também lista o SQL de extração e o que a carga confere no final.

**Esta especificação é a fonte das regras do ETL.** Os relatórios de [`docs/profiling/`](profiling/) guardam a evidência (medições, problemas dos dados, alternativas descartadas). As seções "Regras" desses relatórios foram consolidadas aqui. Se houver diferença, vale este documento.

Fechada em 2026-11-26; revisada em 2026-11-27 com as correções do monitor na Entrega 1 ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)) e conferida numa execução limpa em 2026-11-29 (seção 7). Backup do E-SUS: PEC 5.4.36, **Data de corte 2026-05-12** ([ADR 0001](adr/0001-carga-unica-com-data-de-corte.md)). CNES: competência **202609**. Vocabulário: [`GLOSSARY.md`](../GLOSSARY.md).

## 1. Visão geral

```
E-SUS (VM, role dw_leitura) ──staging-extract──▶ staging.esus.*  ─┐
data/cnes/*.csv ──────────────staging-seed────▶ staging.cnes.*  ─┼─dw-load (PySpark)─▶ dw.* + dw.conferencia
data/regiao-cidada/bairros.csv ─staging-seed──▶ staging.regiao.* ─┘        ▲
                                                       data/referencia/*.csv (regras)
```

- **Staging** é um superconjunto bruto e pseudonimizado. **Todas as regras rodam no PySpark** ([ADR 0008](adr/0008-regras-no-pyspark-sobre-staging-bruto.md)). O Spark lê só o Staging e `data/referencia/`.
- Sem identificadores diretos no Staging (nome, CPF, CNS, telefone, e-mail, logradouro, número, complemento). O CEP completo da residência e a data de nascimento entram ([ADR 0009](adr/0009-staging-pseudonimizado-e-distribuido-por-dump.md), revisado).
- Carga completa a cada execução: o `dw-load` recria o esquema (DDL em `sql/dw/`), grava as dimensões e depois os fatos, por JDBC em modo append.
- Chaves artificiais: `row_number()` sobre a ordenação natural indicada em cada dimensão. O membro "Não informado" tem **chave 0**, e os fatos usam `coalesce(chave, 0)`.
- A Data de corte é lida da tabela `meta` do Staging, gravada pela extração.
- Comandos e estrutura do repositório: ver o ticket de arquitetura resumido nos ADRs 0008 e 0009 (`esus-query`, `cnes-recorte`, `staging-extract`, `staging-seed`, `staging-restore`, `dw-load`).

## 2. Extração para o Staging (`sql/extracao/`)

Um arquivo por tabela, colunas explícitas, sempre com `order by`. `staging-extract` roda cada arquivo como `COPY (<sql>) TO STDOUT` na VM e grava em `staging.esus.<tabela>` por `COPY ... FROM STDIN`, criando a tabela pelos tipos do resultado. O bloqueio de colunas do `esus-query` também se aplica.

### Recorte

- **Pré-natal inteiro** (`tb_pre_natal`, 12.680 linhas). A identidade e a fusão de Gestações ([ADR 0005](adr/0005-identidade-da-gestacao.md)) precisam enxergar também as anteriores a 2022, como no `sql/profiling/08`. O filtro de período roda no Spark.
- **Pessoas:** os prontuários e cidadãos de todos os grupos de prontuário (`co_prontuario_grupo`) que têm algum pré-natal.
- **Registros dessas pessoas a partir de 2021-01-01** (fatos, evoluções de problema). Pela regra "fim ≥ 2022-01-01", a menor DUM possível é 2021-03-13, então a margem cobre a janela de todas as Gestações do período.
- **Tabelas de referência inteiras** (são pequenas e não têm dado pessoal).

### Desempenho: duas fases

O `statement_timeout` da VM é de 15 min. O CTE recursivo do universo de Gestações cruzado com os `tb_fat_*` faz o planejador escolher *nested loop* (ver a skill `esus`). Por isso a extração **não usa o universo na VM**:

1. **Fase 1** (arquivos 01 a 25): tabelas pequenas e o conjunto de pessoas, com filtros por subconsulta simples (grupos com pré-natal).
2. **Fase 2** (arquivos 30 a 35): cada `tb_fat_*` juntado com `unnest(%(fat_cidadaos)s::bigint[])` por `co_fat_cidadao_pec`, com `co_dim_tempo >= 20210101`. O array é a coluna `co_seq_fat_cidadao_pec` de `staging.esus.tb_fat_cidadao_pec` (fase 1), passado pelo Python. **Use o `join unnest`, não `= any(array)`:** com `any`, o planejador varre o índice de `co_fat_cidadao_pec` e busca cada linha no heap de forma aleatória, e 5 das 6 tabelas estouraram os 15 min (medido). Com o `unnest`, ele faz leitura sequencial + hash join, e cada tabela leva menos de 1 min.
3. **Se um dia passar de 15 min** (backup maior, VM mais lenta): fatiar a tabela por ano de `co_dim_tempo` (um `COPY` por ano). Se isso também falhar, a extração aumenta o `statement_timeout` **só na sua sessão** (`SET statement_timeout`; o role permite). A proteção padrão do role não muda.

### Arquivos

Linhas e tempos medidos em 2026-11-26 com `select count(*)` sobre cada consulta, a partir da máquina local (o `COPY` real transfere mais dados, mas o plano é o mesmo).

| Arquivo | Tabela de origem → `staging.esus.*` | Filtro | Linhas | Tempo |
|---|---|---|---|---|
| 01-pre-natal | `tb_pre_natal` | nenhum | 12.680 | 1 s |
| 02-prontuario | `tb_prontuario` | grupos com pré-natal | 11.809 | 1 s |
| 03-cidadao | `tb_cidadao` (nascimento, escolaridade, bairro, CEP, município, `st_ativo`) | cidadãos desses prontuários | 11.809 | 45 s |
| 04-ta-cidadao | `ta_cidadao` (só endereço, data e tipo da auditoria) | cidadãos ativos desses grupos | 106.850 | 54 s |
| 05-fat-cidadao-pec | `tb_fat_cidadao_pec` (só ids) | cidadãos desses prontuários | 9.135 | 50 s |
| 06-problema | `tb_problema` (sem texto livre) | prontuários desses grupos | 38.479 | 2 s |
| 07-problema-evolucao | `tb_problema_evolucao` + data do atendimento (`tb_atend`) | problemas acima, data ≥ 2021-01-01 | 110.466 | 305 s |
| 08 a 22 | `tb_ciap`, `tb_cid10`, `tb_escolaridade`, `tb_tipo_gravidez`, `tb_dim_tempo` (≥ 20210101), `tb_dim_cbo`, `tb_dim_ciap`, `tb_dim_cid`, `tb_dim_procedimento`, `tb_dim_equipe`, `tb_equipe`, `tb_tipo_equipe`, `tb_dim_unidade_saude`, `tb_unidade_saude`, `tb_tipo_unidade_saude` | nenhum | 4 a 14.246 cada | ≤ 2 s cada |
| 23 a 25 | `tb_localidade` (`co_localidade`, `co_uf`, `no_localidade`, `co_ibge`), `tb_uf` (`co_uf`, `co_pais`, `sg_uf`, `no_uf`), `tb_pais` (`co_pais`, `no_pais_portugues`) ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)) | nenhum | 11.412 / 27 / 346 | ≤ 2 s cada |
| 30-fat-atendimento-individual | `tb_fat_atendimento_individual` (ids, tempo, CBO, equipe, unidade, participação, tipo de atendimento) | pessoas + data ≥ 2021-01-01 | 223.523 | 28 s |
| 31-fat-atd-ind-problemas | `tb_fat_atd_ind_problemas` (CIAP, CID) | idem | 245.050 | 21 s |
| 32-fat-atd-ind-procedimentos | `tb_fat_atd_ind_procedimentos` (procedimento avaliado, CBO, equipe, unidade) | idem | 710.438 | 58 s |
| 33-fat-atendimento-odonto | `tb_fat_atendimento_odonto` | idem | 39.496 | 19 s |
| 34-fat-proced-atend | `tb_fat_proced_atend` | idem | 357.266 | 40 s |
| 35-fat-proced-atend-proced | `tb_fat_proced_atend_proced` (procedimento, CBO, equipe, unidade) | idem | 464.661 | 32 s |

Os subfatos (31, 32) trazem o mesmo `co_fat_cidadao_pec` e o mesmo `co_dim_tempo` do atendimento pai em 100% das linhas (medido), por isso são filtrados sozinhos, sem juntar com o pai na VM. Tudo somado, a extração leva cerca de 12 min (8,5 na fase 1, quase todo em `07`; 3,3 na fase 2).

Em `tb_localidade`, 5.841 linhas não têm `co_ibge` e as outras 5.571 têm um código IBGE de 7 dígitos distinto cada. São Carlos é `co_localidade = 10057` (`co_ibge` 3548906): o prefixo `left(co_ibge, 6) = '354890'` casa com uma linha só.

`tb_atend_prof_pre_natal` não entra: as consultas se ligam à Gestação pela Gestante e pela janela, não pela ficha de pré-natal. `tb_bairro` e `tb_logradouro` (DNE) também não: o nome canônico já está no de-para.

### Outras cargas do Staging

| Destino | Origem | Comando |
|---|---|---|
| `staging.meta` | constantes da extração: Data de corte 2026-05-12 (conferida com `sql/profiling/03-data-de-corte.sql`), versão do PEC 5.4.36, data/hora da extração | `staging-extract` |
| `staging.cnes.estabelecimentos` | `data/cnes/estabelecimentos-354890-202609.csv` | `staging-seed` |
| `staging.cnes.tipos_unidade` | `data/cnes/tipos-unidade-202609.csv` | `staging-seed` |
| `staging.regiao.bairros` | `data/regiao-cidada/bairros.csv` (só para a conferência) | `staging-seed` |

## 3. Tabelas de regra (`data/referencia/`)

Lidas direto pelo Spark. As que ainda não existem são criadas na implementação com o conteúdo abaixo.

| Arquivo | Colunas | Conteúdo |
|---|---|---|
| `tipo-procedimento.csv` | `codigo, descricao, categoria, grupo, agravo, boaPratica` | Os 23 membros da Tipo de Procedimento (seção 5.6). `descricao` vazia para os SIGTAP (vem de `tb_dim_procedimento.ds_proced`) |
| `ab-sigtap.csv` | `codigo_ab, codigo_sigtap` | ABEX018 → 0202030300, ABEX019 → 0202031110, ABPG023 → 0214010040, ABPG024 → 0214010058, ABPG025 → 0214010090, ABPG026 → 0214010074 |
| `escolaridade.csv` | `co_escolaridade, escolaridade, nivelEnsino, educacao, modalidade` | De-para da seção 5.2 |
| `cbo.csv` | `regra, prefixo` | `consulta`: 2231, 2251, 2252, 2253, 2235. `exame`: os de consulta + 2234, 3222. `saude_bucal`: 2232, 3224 |
| `tipo-equipe.csv` | `regra, nu_ms` | `consulta`: 70, 76. `saude_bucal`: 70, 71, 76. Exames não filtram equipe |
| `condicoes.csv` | `condicao, sistema, codigo` | `gestacao` (CIAP: W03, W78, W79, W81, W84, W85, ABP001; CID-10 por prefixo: O10–O16, O20–O26, O28–O36, O40, O41, O43–O48, O752, O753, O98, O990–O997, Z321, Z33–Z36, Z640) e `aborto` (CIAP: W82, W83; CID-10 por prefixo: O02–O06, Z303). Códigos CID sem ponto |
| `bairros.csv` | `grafia, bairro, regiao, evidencia` | Já existe (303 grafias, [ADR 0010](adr/0010-bairros-por-de-para-manual.md)). `evidencia` não entra no DW |
| `esperado.csv` | `metrica, valor` | Seção 7 |

Parâmetros fixos no código do ETL: duração máxima 294 dias; A até DUM + 90; 1º trimestre até DUM + 97, 3º a partir de DUM + 196; fusão com DUMs a até 30 dias; aborto por IG < 22 semanas (154 dias) e código até fim + 30 dias; idade plausível de 10 a 55 anos; município de São Carlos no PEC `co_localidade_endereco = 10057`, mais os distritos Água Vermelha (9269) e Santa Eudóxia (10020), que o PEC cadastra como municípios; CEP de distrito 13578 (Região 8) e 13579 (Região 9); participação presencial `co_dim_tp_particip_cidadao ∈ {1, 3}`; escuta inicial `co_dim_tipo_atendimento = 5`; faixas de idade da seção 5.7. As datas do pré-natal (`timestamptz`) viram dia no fuso `America/Sao_Paulo`.

**Nomes de lugar do E-SUS** (`no_localidade`, `no_uf`, `no_pais_portugues`, em maiúsculas na fonte): gravados com a primeira letra de cada palavra em maiúscula e "da", "de", "do", "das", "dos" e "e" em minúsculas ("SÃO CARLOS" → "São Carlos").

## 4. Etapas intermediárias (no Spark)

Antes das dimensões e fatos, o `dw-load` monta quatro conjuntos. Eles não vão para o DW.

### 4.1 Gestação

Fonte: `esus.tb_pre_natal`, `esus.tb_prontuario`, `esus.tb_cidadao`, `esus.tb_problema`, `esus.tb_problema_evolucao`, `esus.tb_ciap`, `esus.tb_cid10`. Evidência: [profiling de Gestação](profiling/gestacao.md), [ADR 0005](adr/0005-identidade-da-gestacao.md).

1. **Cópia escolhida:** uma linha por `co_unico_pre_natal`. Vale a cópia cujo prontuário é do cidadão ativo (`tb_cidadao.st_ativo = 1`); sem ela, a original (`co_seq_pre_natal = co_unico_pre_natal`). DUM, Desfecho, risco, planejamento e tipo saem dessa cópia. `grp` = `co_prontuario_grupo` do prontuário dela.
2. **Inválidas, fora:** sem DUM; Desfecho anterior à DUM.
3. **fim** = menor valor entre o Desfecho e a DUM + 294.
4. **Componentes:** Gestações do mesmo `grp` com janelas [DUM, fim] sobrepostas, ligadas transitivamente. Se todos os pares do componente têm DUMs a até 30 dias, o componente é **fundido** na Gestação de menor `co_unico_pre_natal`, que fica com a própria DUM e os próprios atributos e com o Desfecho dela ou, sem ele, o mais antigo dos outros. O fim é recalculado. Se não, o componente **sai inteiro**.
5. **Período:** entra se o fim for ≥ 2022-01-01 ([ADR 0004](adr/0004-periodo-de-analise-a-partir-de-2022.md)).

Resultado esperado: **8.399 Gestações**. A **Data de referência** é o fim.

### 4.2 Gestante e Residência da Gestação

Fonte: `esus.tb_cidadao`, `esus.ta_cidadao`. Evidência: [profiling de Gestante](profiling/gestante.md).

- **Gestante** = o cidadão ativo do `grp` da Gestação.
- **Residência:** a última linha de `ta_cidadao` da Gestante com `co_tipo_auditoria` ∈ ('I', 'U') e `dt_auditoria::date` ≤ Data de referência, com desempate pelo maior `co_seq_tacidadao`. Sem essa linha (4,1%), o `tb_cidadao` atual. `no_bairro`, `ds_cep` e `co_localidade_endereco` saem **da mesma linha**.

### 4.3 Registros candidatos a Procedimento

Ligação comum: `co_fat_cidadao_pec` → `tb_fat_cidadao_pec.co_cidadao` → `tb_prontuario.co_prontuario_grupo` = `grp` da Gestação, e data (`co_dim_tempo` → `tb_dim_tempo.dt_registro`) entre a DUM e a Data de referência, inclusive. Como as Gestações sobrepostas saíram, cada registro cai em no máximo uma Gestação. CBO e tipo de equipe por `tb_dim_cbo.nu_cbo` e `tb_dim_equipe.nu_ine` → `tb_equipe.nu_ine` → `tb_tipo_equipe.nu_ms`.

| Tipo | Fonte | Filtros | Agrupamento → um Procedimento por |
|---|---|---|---|
| **Consulta de pré-natal** | `tb_fat_atendimento_individual` com pelo menos um `tb_fat_atd_ind_problemas` (por `co_fat_atd_ind`) de condição `gestacao` (`tb_dim_ciap.nu_ciap` ou `tb_dim_cid.nu_cid`) | CBO 1 `consulta`; participação 1 ou 3; equipe 1 `consulta` | (Gestação, dia) |
| **Atividade em saúde bucal** | `tb_fat_atendimento_odonto` | CBO 1 `saude_bucal`; `co_dim_tipo_atendimento` ≠ 5; participação 1 ou 3; equipe 1 `saude_bucal` | registro |
| | `tb_fat_proced_atend` | CBO `saude_bucal`; equipe `saude_bucal` | registro |
| **Exame/teste** | `tb_fat_atd_ind_procedimentos.co_dim_procedimento_avaliado` | código SIGTAP (`tb_dim_procedimento.co_proced`, convertido por `ab-sigtap.csv`) entre os 21 da tabela; CBO 1 `exame`; atendimento pai (`co_fat_atd_ind`) com participação 1 ou 3 | (Gestação, SIGTAP convertido, dia) |
| | `tb_fat_proced_atend_proced.co_dim_procedimento` | mesmo código; CBO `exame` | (idem, juntando as duas fontes) |

Evidência: [consultas e saúde bucal](profiling/consultas-bucal.md), [exames](profiling/exames.md), [ADR 0003](adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md).

### 4.4 Unidade de cada Procedimento

Unidade do registro: `co_dim_unidade_saude_1` (atendimento individual, odonto, procedimentos do atendimento individual) ou `co_dim_unidade_saude` (Ficha de Procedimentos), em `tb_dim_unidade_saude`. Quando um Procedimento junta registros de unidades diferentes, vale o **atendimento individual antes da Ficha de Procedimentos** e, na mesma fonte, o **menor id do fato** (`co_seq_fat_atd_ind`, `co_seq_fat_atend_ind_proced`, `co_seq_fat_proced_atend_proced`). Medido: 0 nulos. Evidência: [unidades](profiling/unidades.md).

## 5. Dimensões

Todas têm o membro "Não informado" com chave 0, exceto Data, Características da Gestação e Tipo de Procedimento, que não precisam dele.

Hierarquias (`≤` = "pertence a"):

| Dimensão | Hierarquia(s) | Descritivos |
|---|---|---|
| Data | `dia` ≤ `mes` ≤ `bimestre` ≤ `quadrimestre` ≤ `ano`; `dia` ≤ `mes` ≤ `trimestre` ≤ `semestre` ≤ `ano` | `diaSemana`, `dataCompleta` |
| Escolaridade | `escolaridade` ≤ `nivelEnsino` ≤ `educacao` | `modalidade` |
| Localidade Residencial | `bairro` ≤ `regiao` ≤ `cidade` ≤ `estado` ≤ `pais` | `cep` |
| Unidade | `bairroUnidade` ≤ `regiaoUnidade` ≤ `cidadeUnidade` ≤ `estadoUnidade` ≤ `paisUnidade`; `tipoUnidade` ≤ `nivelAtencao` | `codigoCNES`, `nome`, `cepUnidade`, `ruaUnidade`, `numeroUnidade` |
| Características da Gestação | não há (bugiganga) | todos |
| Tipo de Procedimento | `descricao` ≤ `categoria` ≤ `grupo` | `codigo`, `agravo`, `boaPratica` |
| Faixa Etária | `idade` ≤ `faixaQuinquenal` ≤ `faixaEtaria` | — |

### 5.1 Data

| Atributo | Fonte | Regra |
|---|---|---|
| `dataKey` | DW | `row_number()` pela data |
| `dia` | gerada | Data do calendário (tipo DATE) |
| `dataCompleta` | gerada | Data para exibição no formato DD/MM/AAAA |
| `mes`, `ano` | gerada | Mês e ano de `dia` |
| `trimestre`, `semestre` | gerada | Trimestre civil (1 a 4) e semestre civil (1 a 2) |
| `bimestre`, `quadrimestre` | gerada | `ceil(mes / 2)`, `ceil(mes / 4)` |
| `diaSemana` | gerada | Nome do dia em português (domingo a sábado) |

Membros: todos os dias de 1º de janeiro do ano da menor data usada pelos fatos até 31 de dezembro do ano da maior (inclui a DUM + 294 das Gestações em curso, até 2027).

### 5.2 Escolaridade

Fonte: Gestante → `esus.tb_cidadao.co_escolaridade` atual → `escolaridade.csv`. Evidência: [profiling de Gestante](profiling/gestante.md), [ADR 0006](adr/0006-dimensao-escolaridade-a-partir-da-lista-do-e-sus.md).

| `co_escolaridade` | `escolaridade` | `nivelEnsino` | `educacao` | `modalidade` |
|---|---|---|---|---|
| 1, 2, 3, nulo | Não informado | Não informado | Não informado | Não informado |
| 4 | Ensino Fundamental 1ª a 4ª séries | Fundamental | Educação básica | Regular |
| 5 | Ensino Fundamental 5ª a 8ª séries | Fundamental | Educação básica | Regular |
| 6 | Ensino Fundamental Completo | Fundamental | Educação básica | Regular |
| 7 | Ensino Fundamental Especial | Fundamental | Educação básica | Especial |
| 8 | Ensino Fundamental EJA - séries iniciais | Fundamental | Educação básica | EJA |
| 9 | Ensino Fundamental EJA - séries finais | Fundamental | Educação básica | EJA |
| 10 | Ensino Médio, Médio 2º Ciclo (Científico, Técnico e etc) | Médio | Educação básica | Regular |
| 11 | Ensino Médio Especial | Médio | Educação básica | Especial |
| 12 | Ensino Médio EJA (Supletivo) | Médio | Educação básica | EJA |
| 13 | Superior, Aperfeiçoamento, Especialização, Mestrado, Doutorado | Superior | Educação superior | Regular |
| 14 | Alfabetização para Adultos (Mobral, etc) | Fundamental | Educação básica | EJA |
| 15 | Nenhum | Nenhum | Nenhuma | Não se aplica |

- Membros: o domínio inteiro do de-para, deduplicado (13 linhas: "Não informado" com chave 0 e os códigos 4 a 15 pela ordem do código).
- `escolaridade` = descrição do E-SUS (`tb_escolaridade.no_escolaridade`), igual à coluna do CSV.
- `educacao` segue a LDB (art. 21): Fundamental e Médio são "Educação básica"; Superior, "Educação superior" ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)).
- Qualidade: nula em 3.914 Gestações (46,6%) e códigos 1 a 3 em 8, então 3.922 no membro "Não informado"; código 14 não aparece. (O profiling mediu 3.918 nulos com o cidadão da cópia escolhida, que em 15 Gestações é inativo; a Gestante é o cidadão ativo do `grp`, 4.2.)

### 5.3 Localidade Residencial

Fonte: Residência da Gestação (4.2) + `bairros.csv` + `esus.tb_localidade`, `esus.tb_uf`, `esus.tb_pais`. Evidência: [Gestante](profiling/gestante.md), [bairros](profiling/bairros.md), [ADR 0010](adr/0010-bairros-por-de-para-manual.md).

| Atributo | Regra | Ausentes |
|---|---|---|
| `lugarKey` | `row_number()` por (`pais`, `estado`, `cidade`, `regiao`, `bairro`, `cep`) | Chave 0 = "Não informado" em todos |
| `cep` | Só os dígitos de `ds_cep` | Vazio → "Não informado" |
| `bairro` | Ver a ordem abaixo | |
| `regiao` | Ver a ordem abaixo | |
| `cidade` | `co_localidade_endereco` da mesma linha → `tb_localidade.no_localidade`; nulo, 9269 ou 10020 (distritos) → 10057 (São Carlos) | Código sem par em `tb_localidade` → "Não informado" |
| `estado` | `tb_localidade.co_uf` → `tb_uf.no_uf` | idem |
| `pais` | `tb_uf.co_pais` → `tb_pais.no_pais_portugues` | idem |

Ordem, aplicada à linha da Residência:

1. **Outro município:** `co_localidade_endereco` não nulo e fora de {10057, 9269, 10020} → `bairro` = `regiao` = "Outro município". Município nulo é tratado como São Carlos. Os distritos de Água Vermelha (9269) e Santa Eudóxia (10020) são de São Carlos, embora o PEC os cadastre como municípios: seguem as regras 2 a 4 (região pelo CEP de distrito ou pelo de-para) e têm `cidade` São Carlos.
2. **Grafia:** `no_bairro` em maiúsculas, sem acento, com cada sequência de caracteres que não são letras ou dígitos trocada por um espaço, sem espaços nas pontas. Vazia → `bairro` = `regiao` = "Não informado".
3. **`bairro`** = coluna `bairro` de `bairros.csv` para a grafia. Grafia ausente do de-para → a própria grafia, e ela é listada em `dw.conferencia`.
4. **`regiao`:** CEP começando com 13578 → "Região 8"; 13579 → "Região 9"; senão, a coluna `regiao` do de-para ("Região 1" a "Região 9" ou "Não mapeado"); grafia ausente → "Não mapeado".

`cidade`, `estado` e `pais` com os nomes formatados como no fim da seção 3. Na residência em outro município, `bairro` e `regiao` são "Outro município" e `cidade`/`estado`/`pais` são os reais ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)); por isso, agrupar sempre pelo caminho completo da hierarquia. A hierarquia é estrita pelo caminho, não pelo nome: há municípios homônimos em estados diferentes (`tb_localidade` tem São Carlos em RO, RS, SC e SP), e cada combinação é um membro. Nas Gestações carregadas, nenhum nome de cidade aparece em dois estados (medido). Vale o mesmo entre `bairro` e `regiao`: a regra 4 dá a região pelo CEP de distrito antes do de-para, então um nome de bairro pode aparecer em duas regiões. Na carga de 2026-11-29 são 3: CENTRO (Região 5 e, com CEP 13578, Região 8), ÁREA RURAL DE SÃO CARLOS (Não mapeado e, com CEP 13579, Região 9) e DISTRITO DE SANTA EUDÓXIA (Região 9 e, com CEP 13578, Região 8). Na dimensão Unidade, CENTRO aparece na Região 5 e na Região 9 (USF Santa Eudóxia).

Membros: as combinações (`cep`, `bairro`, `regiao`, `cidade`, `estado`, `pais`) das Gestações carregadas, mais o membro 0.

Qualidade: 33 Gestações em "Outro município" (24 municípios); 424 "Não mapeado" (5,2% das 8.139 de São Carlos com bairro; Vila Izabel e área rural são os maiores); bairro na Data de referência difere do atual em 19,3%.

### 5.4 Unidade

Fonte: `esus.tb_dim_unidade_saude`, `esus.tb_unidade_saude`, `cnes.estabelecimentos`, `cnes.tipos_unidade`, `bairros.csv`, `esus.tb_localidade`, `esus.tb_uf`, `esus.tb_pais`. Evidência: [unidades](profiling/unidades.md), [ADR 0007](adr/0007-dimensao-unidade-tipo-e-bairro.md).

| Atributo | Fonte | Regra | Sem par / ausente |
|---|---|---|---|
| `unidadeKey` | DW | `row_number()` por `codigoCNES` | 0 = "Não informado" |
| `codigoCNES` | `tb_dim_unidade_saude.nu_cnes` | Só dígitos, `lpad` para 7. Chave de integração com `CO_CNES` | |
| `nome` | `tb_unidade_saude.no_unidade_saude` (casada por CNES) | Como está | |
| `tipoUnidade` | nome do E-SUS; `TP_UNIDADE` do CNES → `tipos_unidade` | Nome começa com "UBS" → "UBS"; "USF" → "USF"; senão, a descrição do tipo CNES | "Não informado" |
| `nivelAtencao` | `tipoUnidade` | "UBS", "USF" ou tipo CNES 01/02 (posto, centro de saúde/unidade básica) → "Atenção primária"; os demais → "Atenção especializada" | "Não informado" |
| `cepUnidade` | CNES `CO_CEP` | Como está | "Não informado" |
| `ruaUnidade` | CNES `NO_LOGRADOURO` | Como está | "Não informado" |
| `numeroUnidade` | CNES `NU_ENDERECO` | Vazio → "S/N" | "Não informado" |
| `bairroUnidade` | CNES `NO_BAIRRO` | Grafia normalizada como em 5.3 → coluna `bairro` de `bairros.csv` (completa os nomes cortados em 20 caracteres). Grafia ausente → a grafia, listada em `dw.conferencia` | "Não informado" |
| `regiaoUnidade` | CNES `CO_CEP` + de-para | Regra 4 de 5.3 com o CEP do CNES | "Não informado" |
| `cidadeUnidade`, `estadoUnidade`, `paisUnidade` | CNES `CO_MUNICIPIO_GESTOR` | Casado com os 6 primeiros dígitos de `tb_localidade.co_ibge`, depois como em 5.3 (`tb_uf`, `tb_pais`, nomes formatados). Hoje: São Carlos, São Paulo, Brasil | "Não informado" |

Membros: as unidades referenciadas pelos Procedimentos carregados ou pela primeira Consulta de pré-natal, mais o membro 0. Qualidade: 39 unidades, todas com par no CNES 202609; 37 com região (UBS Vila Isabel e USF CDHU ficam "Não mapeado"); 35 de atenção primária (as UBS e USF) e 4 de atenção especializada.

### 5.5 Características da Gestação (bugiganga)

Gerada como produto cartesiano dos domínios: 3 × 3 × 4 × 4 = **144 linhas**, `caracterKey` = `row_number()` pela ordem dos domínios abaixo. Sem membro 0 separado (cada combinação já existe).

| Atributo | Domínio | Fonte e regra | Qualidade |
|---|---|---|---|
| `planejamento` | Sim, Não, Não informado | `tb_pre_natal.st_gravidez_planejada` da cópia escolhida: 1 → Sim, 0 → Não, nulo → Não informado | 23,3% Não informado |
| `risco` | Alto risco, Risco habitual, Não informado | `st_alto_risco`: 1 → Alto risco, 0 → Risco habitual (nunca nulo; 0 = não marcado) | 0 Não informado |
| `tipoGravidez` | Única, Gemelar, Tripla ou mais, Não informado | `tp_gravidez`: 1 → Única, 2 → Gemelar, 3 → Tripla ou mais, 4 ou nulo → Não informado | 29,5% Não informado |
| `desfecho` | Parto, Aborto, Em curso, Não informado | Ordem abaixo | |

`faixaEtaria` saiu desta dimensão e virou a dimensão Faixa Etária (5.7, [ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)).

`desfecho`, aplicado em ordem com IG = Desfecho − DUM (Gestação depois da fusão):

1. Desfecho e IG ≥ 154 dias (22 semanas) → **Parto** (6.235)
2. Código de `aborto` (`condicoes.csv`) num problema de qualquer prontuário do `grp`, com data (`dt_inicio_problema` ou, nula, a data do atendimento da evolução) entre a DUM e o fim + 30 dias → **Aborto** (421)
3. Desfecho e IG < 154 dias → **Aborto** (534)
4. Sem Desfecho e DUM + 294 > Data de corte → **Em curso** (839)
5. Os demais → **Não informado** (370)

### 5.6 Tipo de Procedimento

Fonte: `tipo-procedimento.csv` + `esus.tb_dim_procedimento.ds_proced`. Evidência: [exames](profiling/exames.md), [consultas e saúde bucal](profiling/consultas-bucal.md). 23 membros, sem membro "Não informado". `procKey` = `row_number()` por (`grupo`, `categoria`, `codigo`).

| `codigo` | `descricao` | `categoria` | `grupo` | `agravo` | `boaPratica` |
|---|---|---|---|---|---|
| Não se aplica | Consulta de pré-natal | Consulta de pré-natal | Consulta de pré-natal | Não se aplica | A e B |
| Não se aplica | Atividade em saúde bucal | Saúde bucal | Saúde bucal | Não se aplica | K |
| 0214010040, 0214010058, 0214010279 | `ds_proced` | Teste rápido | Exame ou teste | HIV | G e H |
| 0202030300, 0213010500, 0213010780 | `ds_proced` | Exame laboratorial | Exame ou teste | HIV | G e H |
| 0214010074, 0214010082, 0214010252 | `ds_proced` | Teste rápido | Exame ou teste | Sífilis | G e H |
| 0202031098, 0202031110, 0202031179 | `ds_proced` | Exame laboratorial | Exame ou teste | Sífilis | G e H |
| 0214010104, 0214010236 | `ds_proced` | Teste rápido | Exame ou teste | Hepatite B | G |
| 0202030784, 0202030970, 0213010208 | `ds_proced` | Exame laboratorial | Exame ou teste | Hepatite B | G |
| 0214010090, 0214010309 | `ds_proced` | Teste rápido | Exame ou teste | Hepatite C | G |
| 0202030059, 0202030679 | `ds_proced` | Exame laboratorial | Exame ou teste | Hepatite C | G |

Cada código SIGTAP é um membro. Os códigos AB são convertidos antes (`ab-sigtap.csv`) e não viram membros.

### 5.7 Faixa Etária

Gerada no código, sem fonte ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)). Um membro por idade de 10 a 55 anos (46) mais o membro 0: **47 linhas**. `faixaKey` = `row_number()` pela idade; 0 = "Não informado" nos três atributos.

| Atributo | Regra |
|---|---|
| `idade` | "10 anos" a "55 anos" (texto; dois dígitos, então ordena certo) |
| `faixaQuinquenal` | "10 a 14 anos", "15 a 19 anos", …, "45 a 49 anos", "50 a 55 anos" (a última tem 6 idades, porque o limite plausível é 55) |
| `faixaEtaria` | ≤ 19 → "Até 19 anos"; 20 a 34 → "20 a 34 anos"; ≥ 35 → "35 anos ou mais" |

Cada faixa quinquenal cabe inteira numa `faixaEtaria`, então a hierarquia é estrita. Qualidade: 3 Gestações no membro 0 (idade fora de 10 a 55).

## 6. Fatos

### 6.1 FatoAcompanhamento (uma linha por Gestação)

| Atributo/fato | Fonte | Regra | Ausentes |
|---|---|---|---|
| `dataKey` | Gestação (4.1) | Data de referência | — |
| `escKey` | Gestante → 5.2 | Membro da escolaridade atual | 0 |
| `lugarKey` | Residência (4.2) → 5.3 | Membro de (`cep`, `bairro`, `regiao`) | 0 |
| `unidadeKey` | Primeira Consulta de pré-natal (4.3, 4.4) | Unidade do dia da primeira consulta, com o desempate de 4.4 | 0 sem consulta (~31) |
| `caracterKey` | 5.5 | Combinação de `planejamento`, `risco`, `tipoGravidez`, `desfecho` | — |
| `faixaKey` | `idadeDesfecho` → 5.7 | Membro da idade | 0 quando `idadeDesfecho` é nula |
| `idGestacao` (DD) | `co_unico_pre_natal` | Da Gestação depois da fusão (o menor do componente) | — |
| `acompanhamento` | — | 1 | — |
| `qtdConsultas` | 4.3 | Número de Consultas de pré-natal (dias distintos) | 0 |
| `igPrimeiraConsulta` | 4.3 | Semanas completas: `floor((dia da 1ª consulta − DUM) / 7)` | Nula sem consulta |
| `idadeDesfecho` | `tb_cidadao.dt_nascimento` da Gestante | Anos completos até a Data de referência; fora de 10 a 55 → nula | Nula (3) |
| `cumpreA` | | 1 se `igPrimeiraConsulta` ≤ 12 (1ª consulta até DUM + 90), senão 0 | 0 |
| `cumpreB` | | 1 se `qtdConsultas` ≥ 7 | 0 |
| `cumpreG` | Procedimentos de exame | 1 se sífilis, HIV, hepatite B e hepatite C têm, cada um, um Procedimento com `trimestreGestacional` = 1 | 0 |
| `cumpreH` | Procedimentos de exame | 1 se sífilis e HIV têm, cada um, um Procedimento com `trimestreGestacional` = 3 | 0 |
| `cumpreK` | Atividades em saúde bucal | 1 se houver ao menos uma | 0 |
| `pontuacaoC3` | | 10 × `cumpreA` + 9 × (`cumpreB` + `cumpreG` + `cumpreH` + `cumpreK`) | — |

Não armazenados (calculados na consulta, seção 1.5 da Entrega 1): `mediaC3`, `propA` a `propK`, `propAltoRisco`, `propNaoPlanejada`. Por padrão, só com `desfecho` ∈ {Parto, Não informado} ([ADR 0003](adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md)). A pontuação por período inclui as gestantes e puérperas ativas ([ADR 0012](adr/0012-pontuacao-por-periodo-com-gestantes-ativas.md)).

### 6.2 FatoProcedimento (uma linha por Procedimento, com fato contador)

| Atributo | Regra |
|---|---|
| `dataKey` | Dia do Procedimento: o do atendimento, o do teste rápido ou o do registro da avaliação do exame (não a coleta) |
| `procKey` | Consulta → "Consulta de pré-natal"; atividade bucal → "Atividade em saúde bucal"; exame → membro do SIGTAP convertido |
| `unidadeKey` | 4.4 |
| `lugarKey` | O da Residência da Gestação (o mesmo de FatoAcompanhamento) |
| `idGestacao` (DD) | Da Gestação |
| `trimestreGestacional` (DD) | Dias desde a DUM: ≤ 97 → 1; 98 a 195 → 2; ≥ 196 → 3. Vale para todos os tipos |
| `qtdProcedimentos` | Sempre 1. Fato aditivo, agregado por SOMA ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)) |

`procPorGestacao` = SOMA(`qtdProcedimentos`) ÷ SOMA(`acompanhamento`) é calculado na consulta. As consultas usam SOMA(`qtdProcedimentos`), nunca COUNT(*).

## 7. Conferência (`esperado.csv` → `dw.conferencia`)

Ao final, o `dw-load` compara o DW com os valores abaixo, **por igualdade exata** (backup congelado e carga determinística). Uma divergência é avisada no terminal e gravada em `dw.conferencia` (métrica, esperado, obtido, diferença, data/hora), sem falhar a carga. As grafias de bairro ausentes do de-para também são gravadas lá.

| Métrica | Valor | Origem |
|---|---|---|
| Gestações | 8.399 | [gestação](profiling/gestacao.md) |
| `desfecho` Parto / Aborto / Em curso / Não informado | 6.235 / 955 / 839 / 370 | [gestação](profiling/gestacao.md) |
| `cumpreA` / `cumpreB` / `cumpreK` = 1 | 6.874 / 3.984 / 4.708 | [consultas e saúde bucal](profiling/consultas-bucal.md) |
| `cumpreG` / `cumpreH` = 1 | 4.910 / 2.719 | [exames](profiling/exames.md) |
| Procedimentos "Consulta de pré-natal" / "Atividade em saúde bucal" / exame | 53.721 / 13.312 / 61.445 | [unidades](profiling/unidades.md) (53.762 consultas): a consulta 27 contou (Gestação, dia, unidade), e 41 (Gestação, dia) têm duas unidades; com um Procedimento por (Gestação, dia) (4.3), são 53.721 |
| Unidades (sem o membro 0) / com região mapeada | 39 / 37 | [unidades](profiling/unidades.md), [bairros](profiling/bairros.md) |
| Gestações com `regiao` "Não mapeado" | 424 | [bairros](profiling/bairros.md) |
| Gestações com `bairro` "Outro município" | 33 | [Gestante](profiling/gestante.md) (distritos como São Carlos) |
| Gestações com `regiao` "Região 8" / "Região 9" | 97 / 100 | [bairros](profiling/bairros.md) (96 / 100), pelo cidadão ativo (4.2): a Gestação 4699 não tem cópia do cidadão ativo, e a Residência dele tem CEP 13578 |
| Gestações com `escolaridade` "Não informado" | 3.922 | [Gestante](profiling/gestante.md): 3.914 nulas + 8 com códigos 1 a 3, pelo cidadão ativo (5.2) |
| Gestações com `faixaKey` = 0 | 3 | [Gestante](profiling/gestante.md) |
| Gestações com `cidade` ≠ "São Carlos" | 33 | igual a "Outro município" |
| SOMA(`qtdProcedimentos`) = linhas de FatoProcedimento | 128.478 | soma das três categorias acima |
| Linhas de Características da Gestação / Faixa Etária | 144 / 47 | seções 5.5 e 5.7 |
| Unidades de atenção primária / especializada | 35 / 4 | [unidades](profiling/unidades.md) |

Além disso: toda `regiao` do de-para que não for "Não mapeado" precisa vir de um bairro de `regiao.bairros` ou de um CEP de distrito. O `dw-load` confere por máquina o que dá: a região existe em `regiao.bairros` (ou é de CEP de distrito) e, nas linhas de evidência "exato", o `bairro` normalizado está em `regiao.bairros` com a mesma região. Os apelidos dependem da evidência escrita no CSV. Cada falha e cada grafia ausente do de-para viram uma linha em `dw.conferencia` (`de_para_regiao_sem_evidencia`, `bairro_sem_de_para`).

Execução limpa em 2026-11-29 (`docker compose down -v`, `staging-restore` do dump `staging-2026-05-12-2026-11-27.dump`, `staging-seed`, `dw-load`): 28 de 28 métricas batem, sem grafias fora do de-para, em cerca de 4 min (o `dw-load` leva ~230 s). Também conferido: `pontuacaoC3` igual à fórmula em todas as Gestações; FKs declaradas no DDL, sem órfãs, e todo `idGestacao` de FatoProcedimento existe em FatoAcompanhamento com o mesmo `lugarKey`; `unidadeKey` 0 só nas 31 Gestações sem consulta, `faixaKey` 0 só nas 3 com `idadeDesfecho` nula, nenhum `lugarKey` 0; hierarquias estritas em Faixa Etária, Tipo de Procedimento, Escolaridade, Unidade (`tipoUnidade` ≤ `nivelAtencao`) e Localidade pelo caminho (5.3).

## 8. Desvios do modelo da Entrega 1

Todos registrados em ADR e listados, com o texto novo do relatório, em [`mudancas-no-relatorio-entrega-1.md`](mudancas-no-relatorio-entrega-1.md):

| ADR | Desvio |
|---|---|
| [0003](adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md) | Grão por Gestação do município; `desfecho` novo e aborto fora das análises padrão; anti-HTLV fora; sem habilitação CBO×SIGTAP; trimestres por convenção; só presenciais; B conta dias; K aceita eSB e exclui escuta inicial e atividade coletiva |
| [0004](adr/0004-periodo-de-analise-a-partir-de-2022.md) | Só Gestações com Data de referência a partir de 2022 |
| [0005](adr/0005-identidade-da-gestacao.md) | Identidade por `co_unico_pre_natal`, cópia ativa, fusão e exclusões |
| [0006](adr/0006-dimensao-escolaridade-a-partir-da-lista-do-e-sus.md) | Escolaridade = `escolaridade` ≤ `nivelEnsino` + `modalidade`, sem `concluido` |
| [0007](adr/0007-dimensao-unidade-tipo-e-bairro.md) | `tipoUnidade` UBS/USF pelo nome; bairro da unidade pelo de-para |
| [0008](adr/0008-regras-no-pyspark-sobre-staging-bruto.md), [0009](adr/0009-staging-pseudonimizado-e-distribuido-por-dump.md) | Arquitetura: regras no Spark, Staging pseudonimizado (com CEP completo) e distribuído por dump |
| [0010](adr/0010-bairros-por-de-para-manual.md) | Bairros e região por de-para manual, distritos pelo CEP |
| [0011](adr/0011-correcoes-do-monitor-na-entrega-1.md) | Correções do monitor: `qtdProcedimentos` = 1 em FatoProcedimento; hierarquias completadas (cidade/estado/país em Localidade e Unidade, `nivelAtencao`, `educacao`, `grupo`); dimensão Faixa Etária, fora da bugiganga |
| [0012](adr/0012-pontuacao-por-periodo-com-gestantes-ativas.md) | A pontuação por período (consulta 6) conta gestantes e puérperas ativas, com os pontos obtidos até o fim do período; não muda a carga |

## 9. Limitações declaradas

Consultas e atividades remotas não carregadas (−15 Gestações em B); significado da forma de participação inferido; atividade coletiva de saúde bucal fora de K; códigos SIGTAP de 2024 para gestante fora da lista da Nota (+14 em G, +4 em H); data do exame = avaliação (−217 em G pela coleta); escolaridade nula em 46,6%; registro de alto risco crescente por ano; 61 Gestações sobrepostas fora; 5,2% "Não mapeado"; cadastros nunca unificados não tratados (item 28 das mudanças). Detalhes nos relatórios de profiling.

## 10. Decisões pendentes

Nenhuma. A implementação pode ser dividida em tickets de execução (extração, seed, dimensões, fatos, conferência) sem decisões em aberto.
