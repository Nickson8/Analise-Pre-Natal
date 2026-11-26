# Profiling: consultas de pré-natal e saúde bucal

Medido entre 2026-11-14 e 2026-11-15 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`). Só agregados. Universo: as 8.399 Gestações carregadas ([profiling de Gestação](gestacao.md)), com Data de referência a partir de 2022-01-01 ([ADR 0004](../adr/0004-periodo-de-analise-a-partir-de-2022.md)). Cobre as boas práticas A, B e K. As regras seguem o [ADR 0003](../adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md), com os desvios decididos aqui.

## Resumo

- **Fonte: os fatos do PEC.** As consultas (A/B) vêm de `tb_fat_atendimento_individual` + `tb_fat_atd_ind_problemas`, e a saúde bucal (K) de `tb_fat_atendimento_odonto` + `tb_fat_proced_atend`. O transacional dá o mesmo resultado (diferença < 0,5% dos dias com consulta), mas não traz as fichas CDS, que os fatos incluem.
- **Ligação: Gestante + janela.** Todo atendimento se liga à Gestação pelo grupo de prontuários da Gestante e pela janela da DUM até a Data de referência. A FK da ficha de pré-natal (`co_unico_pre_natal`) não é usada, porque perderia 3.653 consultas comuns com código de gestação.
- **Só atendimentos presenciais.** As consultas remotas (a Nota as conta) ficam fora do mapeamento: são pouquíssimas (~0,2% das consultas) e complicariam o ETL.
- **B conta dias:** no máximo uma Consulta de pré-natal por Gestação por dia.
- **Filtro de equipe:** A/B só eSF/eAP (tipos 70/76), como a Nota. Em K, a equipe de saúde bucal (eSB, tipo 71) também conta (desvio).
- **Fora de K:** a escuta inicial e a atividade coletiva.

Resultado com todas as regras ([funil final](consultas-bucal/17-consultas-bucal-regras-finais.md)):

| Boa prática | Gestações que cumprem | % das 8.399 |
|---|---|---|
| A (1ª consulta até DUM + 90 dias, ou seja, até 12s6d) | 6.874 | 81,8 |
| B (≥ 7 dias com consulta) | 3.984 | 47,4 |
| K (≥ 1 atividade em saúde bucal) | 4.708 | 56,1 |

As proporções são sobre todas as Gestações carregadas, incluindo as com aborto e as em curso. As análises padrão usam só "Parto" e "Não informado" (ADR 0003).

## Problemas dos dados e como lidamos com eles

| # | Problema | Volume | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **Duas fontes para a mesma consulta.** O transacional (`tb_atend_prof`) e os fatos (`tb_fat_*`) têm os mesmos atendimentos. Os fatos acrescentam as fichas CDS (154 consultas) e 242 dias-Gestação, e o transacional tem 19 dias que o fato não tem | 57.153 dias-Gestação nas duas fontes | Fonte = fatos. Ficam com o critério da Nota (atendimento individual registrado em qualquer origem) e trazem CBO, unidade, equipe e data já em dimensões | Q1 |
| 2 | **A ficha de pré-natal não cobre todas as consultas.** 3.653 atendimentos de "Consulta" comum por médico/enfermeiro têm CIAP/CID de gestação, mas não têm ficha de pré-natal e, por isso, não têm a FK para a Gestação. Outras 910 fichas de pré-natal caem fora da janela da Gestação | 3.653 + 910 | Ligação pela Gestante (grupo de prontuários) + janela [DUM, Data de referência]. As 910 fora da janela não contam. Como o ADR 0005 tirou da carga as Gestações sobrepostas, cada atendimento cai em no máximo uma janela | Q2 |
| 3 | **Consultas remotas.** A Nota conta consulta presencial ou remota, mas o banco quase não tem remotas: 1 atendimento com o SIGTAP de teleconsulta e ~130 com forma de participação não presencial nas Gestações carregadas | 129 consultas, 15 Gestações a menos em B | **Só presenciais.** A remota fica fora do mapeamento, para não complicar o ETL por um volume desprezível | Q3, Q11, desvio no ADR 0003 |
| 4 | **Forma de participação sem descrição e sem valor antes de out/2023.** A dimensão `tb_dim_tipo_participacao_atend` está vazia. No fato, o código 1 aparece em todos os registros até out/2023 (o campo ainda não existia), o 3 é o dominante depois disso, e 2, 5, 7 e 8 são raros | 37.974 consultas com código 1 e 20.171 com código 3, já com todas as regras | Presencial = código 1 (não informado) ou 3 (presencial). Os significados são **inferidos**: o 3 do fato corresponde ao 2 do transacional, que é o valor dominante | Q11 |
| 5 | **Mais de uma consulta no mesmo dia.** A maior parte dos dias repetidos junta médico e enfermeiro: é uma ida só da gestante | 9.904 consultas em dias repetidos (5.150 a mais, 8,3%). Dos 4.754 dias repetidos, 2.987 são médico + enfermeiro, 1.145 só médico e 622 só enfermeiro | **No máximo 1 Consulta de pré-natal por Gestação por dia.** Tira 295 Gestações de B (de 4.476 para 4.181, antes do filtro de equipe) | Q7, desvio no ADR 0003 |
| 6 | **Profissional fora de eSF/eAP em A/B.** Uma parte das consultas é registrada por equipes de outro tipo | 4.343 consultas (7%) | Ficam fora, como manda a Nota. Custo: −69 Gestações em A e −195 em B | Q8 |
| 7 | **Saúde bucal fica em equipes eSB.** Dentistas e técnicos/auxiliares estão lotados em equipes de saúde bucal (tipo 71). Com o filtro da Nota ao pé da letra (só 70/76), K cai de 5.236 para 1.701 Gestações. O vínculo da eSB com uma eSF/eAP, que o Ministério provavelmente usa, não está no backup | 3.535 Gestações | **K aceita equipes 70, 71 e 76** | Q9, desvio no ADR 0003 |
| 8 | **Escuta inicial registrada como atendimento odontológico.** No fato, a escuta inicial feita por profissional de saúde bucal entra em `tb_fat_atendimento_odonto` (`co_dim_tipo_atendimento = 5`) | 3.295 registros, 451 Gestações | **Não conta para K.** A escuta inicial não é atendimento odontológico | Q5, desvio no ADR 0003 |
| 9 | **Atividade coletiva quase não alcança Gestantes.** A regra da Nota (Atividade 05/06 com flúor ou escovação) só acha participantes identificáveis em 2 Gestações no PEC (atividades só a partir de set/2024) e em 12 nas fichas CDS (casadas por CNS/CPF). Só 1 dessas Gestações não tem também atendimento individual | 14 Gestações | **Fora de K e do ETL.** Declarado como limitação | Q6, desvio no ADR 0003 |
| 10 | **Critério "só SIGTAP" para consulta.** Aceitar consulta só pelo SIGTAP de consulta, sem CIAP/CID de gestação, contaria atendimentos comuns de gestantes (gripe, por exemplo). Na ficha de pré-natal, só 18 atendimentos na janela não têm código de gestação | não medido diretamente | Fica fora, como a Nota. Sem medição extra | Q10 |
| 11 | **Auxiliar de saúde bucal (ASB) na família 3224.** O filtro da Nota é pela família de 4 dígitos, que inclui ASB (322415, 322430) | 398 Gestações só têm K por ASB | Conta, como já decidido | ADR 0003 |
| 12 | **Procedimento por profissional de saúde bucal (MIP).** Quase todas as Gestações com procedimento já têm atendimento odontológico | 131 registros, 107 Gestações | Entra em K, como a Nota pede | ADR 0003 |

Nenhum registro aceito tem unidade nula ou equipe nula. Nenhum atendimento de consulta está cancelado no transacional. A unidade do atendimento coincide com a da lotação do profissional em 100% dos casos.

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

### Consulta de pré-natal (A/B)

Um registro de `tb_fat_atendimento_individual` conta se:

1. tem um problema/condição de gestação em `tb_fat_atd_ind_problemas` (ligado por `co_fat_atd_ind`): CIAP-2 W03, W78, W79, W81, W84, W85 ou ABP001; CID-10 O10–O16, O20–O26, O28–O36, O40, O41, O43–O48, O75.2, O75.3, O98, O99.0–O99.7, Z32.1, Z33–Z36 ou Z64.0 (item 24-f da Nota). Em SQL: `nu_cid ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)'`;
2. o CBO do profissional 1 (`co_dim_cbo_1`) começa com 2231, 2251, 2252, 2253 ou 2235;
3. é presencial: `co_dim_tp_particip_cidadao` ∈ {1, 3};
4. a equipe 1 (`co_dim_equipe_1` → INE → `tb_equipe` → `tb_tipo_equipe.nu_ms`) é do tipo 70 (eSF) ou 76 (eAP);
5. o cidadão está no grupo de prontuários de uma Gestação carregada e a data (`co_dim_tempo`) está entre a DUM e a Data de referência.

Os registros que passam são agrupados por Gestação e dia: **cada par (Gestação, dia) é uma Consulta de pré-natal**.

- **A:** a primeira Consulta de pré-natal é até DUM + 90 dias (12 semanas e 6 dias, pela convenção do ADR 0003).
- **B:** 7 ou mais Consultas de pré-natal.

### Atividade em saúde bucal (K)

Conta um registro, entre a DUM e a Data de referência e no grupo de prontuários da Gestante, de:

- `tb_fat_atendimento_odonto` com CBO 1 começando com 2232 ou 3224, `co_dim_tipo_atendimento` ≠ 5 (escuta inicial) e `co_dim_tp_particip_cidadao` ∈ {1, 3}; ou
- `tb_fat_proced_atend` com CBO começando com 2232 ou 3224 (é o procedimento individual; o consolidado fica em `tb_fat_procedimento`, que não entra).

Nos dois casos, a equipe deve ser do tipo 70, 71 ou 76. **K:** 1 ou mais atividades.

## Mapeamento fonte→alvo (Consultas e saúde bucal)

| Atributo/fato | Fonte | Regra |
|---|---|---|
| Procedimento "Consulta de pré-natal" (FatoProcedimento) | `tb_fat_atendimento_individual` ⋈ `tb_fat_atd_ind_problemas` (`co_fat_atd_ind`), `tb_dim_ciap.nu_ciap`, `tb_dim_cid.nu_cid`, `tb_dim_cbo.nu_cbo` | Regras de "Consulta de pré-natal" acima. Uma linha por Gestação e dia |
| Procedimento "Atividade em saúde bucal" (FatoProcedimento) | `tb_fat_atendimento_odonto`, `tb_fat_proced_atend`, `tb_dim_cbo.nu_cbo` | Regras de "Atividade em saúde bucal" acima. Uma linha por registro |
| Ligação com a Gestação | `co_fat_cidadao_pec` → `tb_fat_cidadao_pec.co_cidadao` → `tb_prontuario.co_prontuario_grupo`; data `co_dim_tempo` → `tb_dim_tempo.dt_registro` | Grupo de prontuários da Gestação carregada e data em [DUM, Data de referência] |
| Data do Procedimento (`dataKey`) | `co_dim_tempo` | Data do atendimento |
| Unidade do Procedimento | `co_dim_unidade_saude_1` (odonto e individual) ou `co_dim_unidade_saude` (procedimento) → `tb_dim_unidade_saude` (CNES) | 0 nulos. Para a Consulta de pré-natal deduplicada no dia, vale a unidade do primeiro registro do dia (menor `co_seq_fat_atd_ind`) |
| Tipo de equipe (filtro, não atributo) | `co_dim_equipe_1`/`co_dim_equipe` → `tb_dim_equipe.nu_ine` → `tb_equipe.nu_ine` → `tb_tipo_equipe.nu_ms` | A/B: 70, 76. K: 70, 71, 76 |
| `qtdConsultas` | Consultas de pré-natal da Gestação | Número de dias distintos com consulta |
| `cumpreA` | Consultas de pré-natal da Gestação | 1ª consulta ≤ DUM + 90 |
| `cumpreB` | `qtdConsultas` | ≥ 7 |
| `cumpreK` | Atividades em saúde bucal da Gestação | ≥ 1 |

Tipo de Procedimento: os membros sem SIGTAP são "Consulta de pré-natal" e "Atividade em saúde bucal" (ver o item 2 de `docs/mudancas-no-relatorio-entrega-1.md`). A forma final dessa dimensão é decidida na especificação fonte→alvo, junto com os exames.

## Limitações

- As consultas e atividades remotas não são carregadas, embora a Nota as conte. O impacto medido é de 15 Gestações a menos em B.
- O significado dos códigos de forma de participação é inferido (a dimensão está vazia no banco).
- Atividade coletiva de saúde bucal fora de K (14 Gestações alcançadas, 1 sem outra atividade).
- K aceita equipe eSB, que a Nota, lida ao pé da letra, não aceita.
- A deduplicação diária e a exclusão da escuta inicial são regras do projeto, não da Nota.

## Arquivos

Todos com `inicio=2022-01-01`. As SQL repetem a base do `sql/profiling/08` (identidade, exclusões e fusão das Gestações).

| Arquivo | Conteúdo | SQL |
|---|---|---|
| [consultas-bucal/11-consultas-fontes.md](consultas-bucal/11-consultas-fontes.md) | ficha de pré-natal × critério da Nota, no transacional | `sql/profiling/11-consultas-fontes.sql` |
| [consultas-bucal/12-consultas-qualidade.md](consultas-bucal/12-consultas-qualidade.md) | CBO, tipo de atendimento, participação, local, teleconsulta, equipe, unidade, consultas no mesmo dia (transacional) | `sql/profiling/12-consultas-qualidade.sql` |
| [consultas-bucal/13-saude-bucal.md](consultas-bucal/13-saude-bucal.md) | K no transacional: tipo de atendimento, CBO, equipe, atividade coletiva (PEC e CDS) | `sql/profiling/13-saude-bucal.sql` |
| [consultas-bucal/14-consultas-transacional-x-fato.md](consultas-bucal/14-consultas-transacional-x-fato.md) | dias com consulta: transacional × fato | `sql/profiling/14-consultas-transacional-x-fato.sql` |
| [consultas-bucal/15-consultas-regras.md](consultas-bucal/15-consultas-regras.md) | A/B com e sem deduplicação diária e filtro de equipe; composição dos dias repetidos | `sql/profiling/15-consultas-regras.sql` |
| [consultas-bucal/16-saude-bucal-fato.md](consultas-bucal/16-saude-bucal-fato.md) | K no fato: origem, filtros de equipe, sem ASB, fato × transacional | `sql/profiling/16-saude-bucal-fato.sql` |
| [consultas-bucal/17-consultas-bucal-regras-finais.md](consultas-bucal/17-consultas-bucal-regras-finais.md) | funil com as regras finais de A, B e K | `sql/profiling/17-consultas-bucal-regras-finais.sql` |

As SQL 11 a 17 materializam a leitura de `tb_atend_prof` e enganam o planejador sobre o tamanho do universo de Gestações (`generate_series(1, (select 1))`), porque sem isso estouram o `statement_timeout` de 15 min (ver os comentários no código).
