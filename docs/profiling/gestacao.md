# Profiling: Gestação e suas características

Medido em 2026-11-14 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`). Só agregados. O período de análise é o das Gestações com Data de referência a partir de 2022-01-01 ([ADR 0004](../adr/0004-periodo-de-analise-a-partir-de-2022.md)).

## Resumo

- **O DW carrega 8.399 Gestações.** O ponto de partida são as 9.888 linhas de `tb_pre_natal` do período, que correspondem a 9.368 Gestações distintas.
- **Desfecho:** Parto 6.235 (74,2%) · Aborto 955 (11,4%) · Em curso 839 (10,0%) · Não informado 370 (4,4%). As análises padrão usam só Parto e Não informado (7.605 Gestações).
- **Fonte única:** todos os atributos da Gestação vêm de `tb_pre_natal`. O código de aborto vem de `tb_problema`/`tb_problema_evolucao` do mesmo grupo de prontuários. O esquema estrela do PEC (`tb_fat_*`) não tem `co_seq_pre_natal`, Desfecho, tipo de gravidez nem alto risco.

## Problemas dos dados e como lidamos com eles

Números das Gestações do período (Data de referência ≥ 2022-01-01). As linhas 1 a 6 vêm do [funil do universo](gestacao/08-universo.md), e as demais são medidas sobre as 8.399 carregadas ([desfecho e atributos](gestacao/09-desfecho-e-atributos.md), [por ano](gestacao/10-por-ano.md)).

| # | Problema | Gestações | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **Cópias de unificação.** Quando o PEC unifica cidadãos, ele copia o pré-natal para cada prontuário do grupo, e `co_seq_pre_natal` conta a mesma gravidez de 2 a 4 vezes (9.888 linhas para 9.368 Gestações) | 490 | A Gestação é `co_unico_pre_natal`, e as consultas já se ligam por ele | ADR 0005 |
| 2 | **Cópias divergentes.** As cópias de uma mesma Gestação têm DUM, Desfecho, risco, planejamento ou tipo diferentes, porque são editadas separadamente depois da unificação | 247 | Vale a cópia no cidadão ativo (`st_ativo = 1`), que existe uma só por grupo. Sem cópia ativa, vale a original | ADR 0005 |
| 3 | **Sem DUM.** Registros retroativos: 823 dos 825 não têm nenhuma consulta. Sem DUM não há IG, trimestre, A, G nem H | 825 | **Fora da carga** | ADR 0005 |
| 4 | **Desfecho anterior à DUM** (erro de data) | 8 | **Fora da carga** | ADR 0005 |
| 5 | **A mesma gravidez aberta duas vezes.** Gestações da mesma pessoa com janelas sobrepostas e DUMs a até 30 dias, todas com consultas | 75 absorvidas, em 74 grupos | **Fundidas** na de menor `co_unico_pre_natal`, que fica com as próprias DUM e atributos, o Desfecho dela (ou o mais antigo dos outros) e as consultas de todas | ADR 0005 |
| 6 | **Gestações sobrepostas com DUMs a mais de 30 dias.** Não há como saber qual registro está certo | 61 | **Fora da carga**, com o grupo inteiro. Declarado como limitação | ADR 0005 |
| 7 | **Desfecho registrado com atraso** (mais de 42 semanas depois da DUM). A data do Desfecho é a do registro, não a do parto | 751 | O fim da Gestação (Data de referência e fim da janela dos Procedimentos) é o Desfecho ou a DUM + 294, o que vier primeiro. O tipo continua "Parto" | Glossário (Data de referência) |
| 8 | **Encerrada antes de 22 semanas sem código de aborto.** Em média 2,6 consultas | 534 | `desfecho` = "Aborto" (definição da OMS) | ADR 0003 |
| 9 | **Código de aborto numa Gestação que chegou a 22 semanas ou mais** (antecedente ou erro de código) | 58 | `desfecho` = "Parto", porque a IG no Desfecho prevalece | ADR 0003 |
| 10 | **Sem Desfecho e com o prazo vencido** (DUM + 294 antes da Data de corte). Gestações que ninguém encerrou | 370 | `desfecho` = "Não informado", e a Data de referência é DUM + 294. Continuam nas análises padrão | ADR 0003 |
| 11 | **Em curso na Data de corte.** Ainda não podiam cumprir B e H (truncadas) | 839 | `desfecho` = "Em curso", fora das análises padrão | ADR 0003 |
| 12 | **Planejamento não registrado** | 1.960 (23,3%) | `planejamento` = "Não informado". As consultas não servem de fonte alternativa (recuperariam 46 casos no backup todo) | Mapeamento abaixo |
| 13 | **Tipo de gravidez nulo ou "Ignorada"** | 2.476 (29,5%) | `tipoGravidez` = "Não informado" | Mapeamento abaixo |
| 14 | **Risco nunca nulo.** No PEC, alto risco é uma marcação: o 0 quer dizer "não marcado", não necessariamente "avaliado como habitual" | todas | 0 vira "Risco habitual". "Não informado" fica vazio. Declarado como limitação | Mapeamento abaixo |
| 15 | **O registro de alto risco cresce com o tempo:** 12,8% em 2022, 17,7% em 2023, 23,7% em 2024, 38,9% em 2025. Parece mudança de prática de registro, não de população | — | Nada na carga. `propAltoRisco` por ano deve ser lido com essa ressalva | Limitação |
| 16 | **Implantação do PEC** (233 consultas de pré-natal em 2018, mais de 10 mil por ano a partir de 2022) | 2.406 antes de 2022 | Fora do período de análise | ADR 0004 |

Ficam abertos, fora do alcance deste profiling: cidadãos duplicados que **nunca foram unificados** no PEC (não dá para detectar só com agregados) e Gestações registradas apenas por CIAP/CID, sem pré-natal (fora por decisão do ADR 0003).

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

### Identidade e universo

1. Uma Gestação para cada `co_unico_pre_natal`, com a linha escolhida sendo a cópia no cidadão ativo ou, sem ela, a original.
2. Ficam fora as Gestações sem DUM e as com Desfecho anterior à DUM.
3. As Gestações do mesmo `co_prontuario_grupo` cujas janelas [DUM, fim] se sobrepõem formam um componente. Se todos os pares do componente têm DUMs a até 30 dias, o componente é fundido. Se não, sai inteiro.
4. **fim** = menor valor entre o Desfecho e a DUM + 294 (= Data de referência). A Gestação entra se o fim for ≥ 2022-01-01.

### Desfecho

Aplicado em ordem, com a IG = Desfecho − DUM:

| Ordem | Condição | `desfecho` | Gestações |
|---|---|---|---|
| 1 | Desfecho e IG ≥ 22 semanas | Parto | 6.235 (751 com Desfecho depois de 42 semanas e 58 com código de aborto) |
| 2 | Código de aborto (CIAP-2 W82/W83, CID-10 O02–O06, Z30.3) no grupo de prontuários, entre a DUM e o fim + 30 dias | Aborto | 421 |
| 3 | Desfecho e IG < 22 semanas | Aborto | 534 |
| 4 | Sem Desfecho e DUM + 294 depois da Data de corte | Em curso | 839 |
| 5 | Os demais casos (sem Desfecho, prazo vencido) | Não informado | 370 |

### Por ano da Data de referência

| Ano | Gestações | Parto | Aborto | Em curso | Não informado | % alto risco |
|---|---|---|---|---|---|---|
| 2022 | 1.692 | 1.472 | 144 | 0 | 76 | 12,8 |
| 2023 | 1.772 | 1.486 | 211 | 0 | 75 | 17,7 |
| 2024 | 1.732 | 1.417 | 252 | 0 | 63 | 23,7 |
| 2025 | 1.732 | 1.395 | 271 | 0 | 66 | 38,9 |
| 2026 | 1.421 | 465 | 76 | 790 | 90 | 36,5 |
| 2027 | 50 | 0 | 1 | 49 | 0 | 2,0 |

Em 2027 só há Gestações em curso, com DUM a partir de março de 2026. O número de abortos por ano cresce junto com o alto risco, o que vale investigar se P3 for analisado por ano.

## Mapeamento fonte→alvo (Gestação)

| Atributo/fato | Fonte | Regra |
|---|---|---|
| `idGestacao` (DD) | `tb_pre_natal.co_unico_pre_natal` | Da Gestação depois da fusão (menor `co_unico_pre_natal` do componente) |
| `acompanhamento` | — | 1 por Gestação carregada (regras de identidade e universo acima) |
| `dataKey` (Data de referência) | `tb_pre_natal.dt_desfecho`, `dt_ultima_menstruacao` | fim = menor valor entre o Desfecho e a DUM + 294 |
| `desfecho` | `tb_pre_natal.dt_desfecho`, `dt_ultima_menstruacao`; `tb_problema` + `tb_problema_evolucao` (CIAP `tb_ciap.co_ciap`, CID `tb_cid10.nu_cid10`), ligados por `tb_prontuario.co_prontuario_grupo`; data do problema = `dt_inicio_problema` ou a data do atendimento da evolução | Tabela "Desfecho" acima, com Data de corte 2026-05-12 |
| `planejamento` | `tb_pre_natal.st_gravidez_planejada` (cópia escolhida) | 1 → "Sim", 0 → "Não", nulo → "Não informado" |
| `risco` | `tb_pre_natal.st_alto_risco` (cópia escolhida, último valor; o histórico fica em `ta_pre_natal`) | 1 → "Alto risco", 0 → "Risco habitual" |
| `tipoGravidez` | `tb_pre_natal.tp_gravidez` → `tb_tipo_gravidez` | 1 "Única", 2 "Gemelar", 3 "Tripla ou mais", 4 (Ignorada) ou nulo → "Não informado" |
| Janela dos Procedimentos | DUM e fim da Gestação fundida | Um Procedimento conta se cair entre a DUM e o fim. As consultas se ligam por `tb_atend_prof_pre_natal.co_unico_pre_natal` de todas as Gestações do componente |
| Ligação com a Gestante | `tb_pre_natal.co_prontuario` → `tb_prontuario.co_cidadao` (cópia escolhida, no cidadão ativo) | Os dados da Gestante vêm do cidadão ativo do grupo (profiling de Gestante) |

`faixaEtaria` e `idadeDesfecho` usam a Data de referência daqui e a data de nascimento da Gestante, que é definida no profiling de Gestante.

## Arquivos

| Arquivo | Conteúdo | SQL |
|---|---|---|
| [gestacao/08-universo.md](gestacao/08-universo.md) | funil, da linha de `tb_pre_natal` até a Gestação carregada | `sql/profiling/08-gestacao-universo.sql` (`inicio=2022-01-01`) |
| [gestacao/09-desfecho-e-atributos.md](gestacao/09-desfecho-e-atributos.md) | `desfecho` por regra, risco, planejamento e tipoGravidez, com média de consultas | `sql/profiling/09-gestacao-desfecho-e-atributos.sql` (`inicio=2022-01-01`, `data_corte=2026-05-12`) |
| [gestacao/10-por-ano.md](gestacao/10-por-ano.md) | volume por ano da Data de referência e por desfecho | `sql/profiling/10-gestacao-por-ano.sql` (mesmos parâmetros) |
| [gestacoes-com-aborto.md](gestacoes-com-aborto.md) | medição inicial do aborto (todas as linhas, antes destas regras). Corrigida: a IG nula agora tem faixa própria | `sql/profiling/07-gestacoes-com-aborto.sql` |

Os SQL 09 e 10 repetem a base do 08 (identidade, exclusões, fusão), que é a referência para a regra do ETL.
