# Inventário do catálogo do E-SUS e Data de corte

Medido em 2026-11-08 no backup do E-SUS (PostgreSQL 12.22, banco `esus`, role `dw_leitura`). Só metadados e agregados.

## Resumo

- **Versão do PEC: 5.4.36.** A chave `VERSAOBANCODADOS` de `tb_config_sistema` vale `5.4.36`, e o Liquibase (`tb_migracao`) aplicou as migrações 5.4.34 e 5.4.36 em 2026-05-05. O catálogo comunitário usado na pesquisa do modelo é do 5.5.28, ou seja, de uma versão mais nova que o backup.
- **Data de corte: 2026-05-12 (terça-feira).** É o último dia com atendimentos, tanto no transacional (`tb_atend_prof`, `tb_exame_requisitado`) quanto no esquema estrela (`tb_fat_*`). O volume desse dia é normal (5391 `tb_atend_prof`), então o dia está completo. Os dias 13 e 14 têm só 114 revisões administrativas (`tb_revisao`) e nenhum atendimento.
- **O esquema estrela acompanha o transacional até o último dia.** Não existe defasagem de processamento perto da Data de corte (ver [volume diário](catalogo/volume-diario-final.md)).
- **Tamanho:** 1105 tabelas e 6 visões materializadas no esquema `public` (o único esquema de usuário), cerca de 220 GB com índices. Há 10.054 colunas e 1555 FKs declaradas.

## Arquivos

| Arquivo | Conteúdo | SQL |
|---|---|---|
| [catalogo/tabelas.csv](catalogo/tabelas.csv) | tabela, tipo, família, linhas estimadas, bytes, nº de colunas | `sql/profiling/01-catalogo-tabelas.sql` |
| [catalogo/colunas.csv](catalogo/colunas.csv) | tabela, posição, coluna, tipo, nulável | `sql/profiling/02-catalogo-colunas.sql` |
| [catalogo/fks.csv](catalogo/fks.csv) | FKs declaradas (colunas → tabela/colunas referenciadas) | `sql/profiling/05-catalogo-fks.sql` |
| [catalogo/versao-do-pec.md](catalogo/versao-do-pec.md) | versão em `tb_config_sistema` e últimas migrações | `sql/profiling/06-versao-do-pec.sql` |
| [catalogo/data-de-corte.md](catalogo/data-de-corte.md) | data máxima por tabela/coluna e registros depois da Data de corte | `sql/profiling/03-data-de-corte.sql` (`limite=2026-05-12`) |
| [catalogo/volume-diario-final.md](catalogo/volume-diario-final.md) | atendimentos por dia de 27/04 a 15/05/2026, transacional × fatos | `sql/profiling/04-volume-diario-final.sql` |

Para regenerar: `uv run esus-query sql/profiling/<arquivo>.sql [-p ...] --out <destino>` (ver os cabeçalhos dos arquivos).

**Linhas estimadas** vêm de `pg_class.reltuples`, sem contagem linha a linha, e podem estar defasadas. Exemplo: `tb_fat_atendimento_individual` aparece com 2,20 milhões estimadas e tem 3,04 milhões reais. Use as estimativas para ordem de grandeza, e `count(*)` quando o número importar. As contagens exatas das tabelas principais estão em [data-de-corte.md](catalogo/data-de-corte.md).

## Famílias de tabelas

| Família | Tabelas | Linhas estimadas | Tamanho |
|---|---:|---:|---:|
| `tb_*` (transacional, cadastros, tabelas de domínio) | 453 | 227 mi | 111,6 GB |
| `tb_fat_*` (fatos do esquema estrela interno) | 52 | 46 mi | 52,8 GB |
| `ta_*` (auditoria por trigger) | 170 | 109 mi | 36,7 GB |
| `tl_*` (histórico Envers, data em `tb_revisao`) | 256 | 52 mi | 11,8 GB |
| `rl_*` (relacionamentos N:N) | 82 | 28 mi | 7,1 GB |
| `mv_*` (visões materializadas de busca ativa de vacinas) | 6 | 2,3 mi | 1,1 GB |
| `tb_dim_*` (dimensões do esquema estrela) | 88 | 0,8 mi | 0,25 GB |

As maiores tabelas não interessam ao DW: `tb_auditoria_evento` (22,8 GB), `tb_lote_transp_item_nodo` (13,6 GB) e `tb_dado_transp` (10,9 GB). Das relevantes, a maior é `tb_fat_atd_ind_procedimentos` (8,9 mi de linhas, 10,8 GB).

## Tabelas em destaque para o pré-natal

Contagens exatas quando medidas, senão estimativa (`~`).

| Tabela | Linhas | Tamanho | Colunas |
|---|---:|---:|---:|
| `tb_pre_natal` | 12.680 | 3 MB | 9 |
| `tb_atend_prof_pre_natal` | ~55 mil | 8 MB | 5 |
| `tb_fat_rel_op_gestante` | ~27 mil | 26 MB | 16 |
| `tb_atend` | 4.976.746 | 5,4 GB | 22 |
| `tb_atend_prof` | 5.675.068 | 6,6 GB | 27 |
| `tb_atend_prof_odonto` | ~303 mil | 38 MB | 3 |
| `tb_exame_requisitado` | 6.542.642 | 2,2 GB | 14 |
| `tb_fat_atendimento_individual` | 3.040.455 | 4,0 GB | 81 |
| `tb_fat_atd_ind_procedimentos` | 8.895.565 | 10,8 GB | 28 |
| `tb_fat_atd_ind_exames` | ~745 mil | 671 MB | 29 |
| `tb_fat_proced_atend` | 4.780.879 | 4,4 GB | 40 |
| `tb_fat_proced_atend_proced` | ~3,9 mi | 3,5 GB | 23 |
| `tb_fat_atendimento_odonto` | 590.415 | 1,5 GB | 81 |
| `tb_fat_atend_odonto_proced` | ~1,1 mi | 1,4 GB | 28 |
| `tb_cidadao` | ~355 mil | 731 MB | 80 |
| `tb_fat_cidadao_pec` | ~329 mil | 1,2 GB | 15 |
| `tb_fat_cad_individual` | ~604 mil | 1,1 GB | 137 |
| `tb_fat_cad_domiciliar` | ~313 mil | 1,4 GB | 70 |
| `tb_unidade_saude` | ~176 | < 1 MB | 25 |
| `tb_dim_unidade_saude` | ~68 | < 1 MB | 6 |
| `tb_dim_procedimento` | ~1,6 mil | 1 MB | 7 |
| `tb_dim_cbo` | ~1,1 mil | 1 MB | 5 |
| `tb_dim_tempo` | ~81 mil (até 2027-12-31) | 7 MB | 6 |

A lista completa das 52 tabelas `tb_fat_*` e das 88 `tb_dim_*` está em [tabelas.csv](catalogo/tabelas.csv) (filtre `familia`). Algumas dimensões existem mas estão vazias, por exemplo `tb_dim_condicao_maternal` e `tb_dim_situacao_problema`.

## Data de corte

| Origem | Data máxima | Registros depois de 2026-05-12 |
|---|---|---:|
| `tb_atend_prof.dt_inicio` | 2026-05-12 | 0 |
| `tb_exame_requisitado.dt_solicitacao` | 2026-05-12 | 0 |
| `tb_fat_atendimento_individual.co_dim_tempo` | 2026-05-12 | 0 |
| `tb_fat_atd_ind_procedimentos.co_dim_tempo` | 2026-05-12 | 0 |
| `tb_fat_proced_atend.co_dim_tempo` | 2026-05-12 | 0 |
| `tb_fat_atendimento_odonto.co_dim_tempo` | 2026-05-12 | 0 |
| `tb_pre_natal.dt_desfecho` | 2026-05-07 | 0 |
| `tb_pre_natal.dt_ultima_menstruacao` | 2026-04-09 | 0 |
| `tb_revisao.dt_revisao` | 2026-05-14 | 114 |
| `tb_atend.dt_inicio` | 2026-12-02 | 156 |

- As 156 linhas futuras de `tb_atend` têm todas `st_atend = 1` e nenhum `tb_atend_prof`: são atendimentos agendados ou abertos que nunca aconteceram. O ETL deve medir a Data de corte por `tb_atend_prof` ou pelos fatos, nunca por `max(tb_atend.dt_inicio)`.
- A queda nos dias 1º e 2 de maio é o feriado de 1º de Maio, não uma lacuna nos dados.
- O servidor que hospeda o backup foi iniciado em 2026-08-31 (`pg_postmaster_start_time`). Na mesma data, o PEC gravou `DATAULTIMAGERACAOLOTECOMPLETA = 31/08/2026` em `tb_config_sistema`: provavelmente uma ação do próprio PEC ao subir sobre o backup restaurado, sem dados clínicos novos (nenhum atendimento depois de 12/05). As estatísticas de uso (`pg_stat_*`) foram zeradas nessa data. As estatísticas do otimizador (`pg_stats`) existem para 648 tabelas.

## Cruzamento com "Modelo de dados do PEC e-SUS APS para pré-natal"

Foram conferidas, no catálogo real, 46 tabelas e as colunas que a pesquisa cita (script ad hoc sobre `colunas.csv` e `fks.csv`). Todas as tabelas existem. Quase todas as colunas também; as divergências são estas:

| Pesquisa (PEC 5.5.28) | Backup (PEC 5.4.36) | Consequência |
|---|---|---|
| `tb_pre_natal` tem 10 colunas, incluindo `tp_fonte_idade_gestacional` | **9 colunas, sem `tp_fonte_idade_gestacional`** (também ausente de `ta_pre_natal`) | Confirma que a coluna é posterior ao 5.4.36. A fonte da idade gestacional não existe no backup. |
| `tb_problema.co_cid11` | **não existe** | Só CIAP (`co_ciap`) e CID-10 (`co_cid10`). |
| subfatos ligados ao pai "sem constraint declarada" | **FKs fato→dimensão são declaradas** (664 FKs saem de `tb_fat_*`); **subfato→fato pai, em geral não** (só `tb_fat_atd_ind_encaminhamentos → tb_fat_atendimento_individual`) | As junções com dimensões são garantidas pelo banco. As junções subfato→fato continuam lógicas. |
| `tb_fat_atd_ind_procedimentos.co_dim_cbo` | é `co_dim_cbo_1` / `co_dim_cbo_2` (e o mesmo par para profissional, unidade e equipe) | Só o nome; o padrão `_1`/`_2` vale também para o subfato. |
| `tb_fat_proced_atend_proced` ligado a `tb_fat_proced_atend` | a coluna de ligação é **`co_fat_procedimento`**, presente nas duas tabelas (sem FK) | Usar `co_fat_procedimento` na junção. |

Confirmado no catálogo (antes era inferência ou dependia do 5.5.28):

- `tb_atend_prof_pre_natal.co_atend_prof_pre_natal` **é FK** para `tb_atend_prof.co_seq_atend_prof` (subtipo 1:1).
- `tb_pre_natal` tem FKs declaradas para `tb_prontuario`, `tb_problema` e `tb_tipo_gravidez`.
- `tb_fat_atendimento_individual.co_dim_tempo_dum` é FK para `tb_dim_tempo`.
- `tb_dim_unidade_saude` tem só `nu_cnes`, `no_unidade_saude`, `no_bairro`, `st_registro_valido` e `ds_filtro`, sem tipo de unidade.
- Existem `tb_fat_rel_op_gestante` (com `co_gestacao`), `tb_acomp_cidadaos_vinculados` (com os dois bairros), `tl_cidadao`, `tl_pre_natal` e `tb_antecedente`, com as colunas citadas.
