# Profiling: exames e testes de sífilis, HIV e hepatites

Medido em 2026-11-15 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`). Só agregados. Universo: as 8.399 Gestações carregadas ([profiling de Gestação](gestacao.md)), com Data de referência a partir de 2022-01-01 ([ADR 0004](../adr/0004-periodo-de-analise-a-partir-de-2022.md)). Cobre as boas práticas G e H. As regras seguem o [ADR 0003](../adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md).

## Resumo

- **Fonte: os fatos do PEC.** Testes rápidos e Exames avaliados vêm de `tb_fat_atd_ind_procedimentos.co_dim_procedimento_avaliado` (atendimento individual) e de `tb_fat_proced_atend_proced` (Ficha de Procedimentos). `tb_fat_atd_ind_exames` não tem nenhum dos códigos. O transacional (`tb_exame_requisitado`) dá o mesmo G (4.915 contra 4.910).
- **Lista de códigos: a da Nota, ao pé da letra**, sem o anti-HTLV, com **todos** os códigos AB convertidos para o SIGTAP: ABEX018/019 e também ABPG023 a 026. Sem a conversão, G cai de 4.910 para 2.107.
- **Data: a do registro** (o atendimento em que o exame foi avaliado, ou a data do teste rápido), não a da coleta.
- **Um Procedimento de exame por (Gestação, SIGTAP, dia).** 29% dos registros são o mesmo teste em duas fichas no mesmo dia.
- **Filtros:** CBO de G/H (2231, 2251, 2252, 2253, 2235, 2234, 3222) e só atendimentos presenciais, sem filtro de equipe.

Resultado com todas as regras ([cenário 1](exames/18-exames-fontes-e-regras.md)):

| Boa prática | Gestações que cumprem | % das 8.399 |
|---|---|---|
| G (sífilis, HIV, hepatite B e C, todos até 13s6d) | 4.910 | 58,5 |
| H (sífilis e HIV a partir de 28s) | 2.719 | 32,4 |

Por agravo: no 1º trimestre, sífilis 6.010, HIV 5.757, hepatite B 5.699 e hepatite C 5.278; no 3º, sífilis 3.221 e HIV 2.756. 7.464 Gestações (88,9%) têm pelo menos um registro em algum momento. As proporções são sobre todas as Gestações carregadas, incluindo as com aborto e as em curso, que não podiam cumprir H. As análises padrão usam só "Parto" e "Não informado" (ADR 0003).

## Problemas dos dados e como lidamos com eles

| # | Problema | Volume | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **Testes rápidos registrados com código AB.** Os testes rápidos de HIV, hepatite C e sífilis para a população geral aparecem como ABPG024, ABPG025 e ABPG026, nunca pelo SIGTAP (0214010058, 0214010090 e 0214010074 têm 0 registros). O mesmo vale para a sorologia de HIV (ABEX018) e o VDRL (ABEX019) | G = 2.107 sem conversão, 4.910 com ela | Conversão para o SIGTAP equivalente, seguindo `tb_dim_procedimento.co_seq_dim_proced_ref_ab` e a LEDI: ABEX018 → 0202030300, ABEX019 → 0202031110, ABPG023 → 0214010040, ABPG024 → 0214010058, ABPG025 → 0214010090, ABPG026 → 0214010074 | Q1, ADR 0003 |
| 2 | **Códigos SIGTAP novos, por população.** Desde 2024, a tabela SIGTAP separa os testes em "população geral", "em gestante" e "parceiro" (ex.: 0214010228/0236/0244 para HBsAg rápido, 0202031454 para HBsAg laboratorial em gestante). A lista da Nota mistura os antigos e alguns novos e deixa de fora, por exemplo, o HBsAg e o anti-HCV laboratoriais em gestante | +14 em G e +4 em H se entrassem. Confirmatórios (FTA-ABS, Western blot etc.): mais +26 e +20 | **Fora**, como na Nota. Limitação declarada | Q1 |
| 3 | **Códigos de parceiro no prontuário da gestante.** Testes do parceiro registrados na ficha dela | ~20 Gestações por fonte | Fora (não são exames da Gestante) | Q1 |
| 4 | **Exames só solicitados.** Mais da metade das solicitações nunca aparece como avaliada | +1.040 em G e +800 em H se contassem | Não contam, como a Nota | ADR 0003 |
| 5 | **Coleta × avaliação.** O exame é coletado num dia e avaliado numa consulta posterior: mediana de 17 dias (p25 = 9, p75 = 28, p90 = 55). 3.059 exames coletados no 1º trimestre só são avaliados depois dele | Pela data da coleta: G +217, H −99 | **Data do registro** (avaliação). É o dado que o SIAPS usa, e a data da coleta só está no transacional, que não tem as fichas CDS | Q2 |
| 6 | **O mesmo teste em duas fichas.** O teste rápido feito no atendimento aparece no subfato do atendimento individual e também na Ficha de Procedimentos, no mesmo dia | 24.835 registros a mais (29%); 23.523 trios (Gestação, SIGTAP, dia) em ambas as fontes, em 4.376 Gestações | **Um Procedimento por (Gestação, SIGTAP convertido, dia)** | Q4 |
| 7 | **Testes rápidos registrados por profissional de saúde bucal.** Aparecem em `tb_fat_atend_odonto_proced` | 405 Gestações com algum teste ali | Fora: o CBO não está na lista de G/H, e a ficha odontológica não é fonte da Nota para G/H. O filtro de CBO tira 115 Gestações de G e 115 de H | Q3, ADR 0003 |
| 8 | **Exames avaliados em atendimento remoto** | 1 Gestação | Só presenciais (participação 1 ou 3), como em A/B/K. A Ficha de Procedimentos não tem o campo e entra inteira | Q3 |
| 9 | **Sorologia de hepatite B anti-HBs (0202030636).** Não está na lista da Nota (mede imunidade, não infecção) | 794 avaliações em 756 Gestações | Não conta para G | ADR 0003 |
| 10 | **Anti-HTLV** (0202030318, 0202031535/1543) | 374 avaliações em 354 Gestações | Fora do DW | ADR 0003 |

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

Um registro conta para G/H se:

1. vem de `tb_fat_atd_ind_procedimentos` com o código em `co_dim_procedimento_avaliado`, ou de `tb_fat_proced_atend_proced.co_dim_procedimento`;
2. o código (`tb_dim_procedimento.co_proced`), depois da conversão AB, está na lista abaixo;
3. o CBO do profissional (`co_dim_cbo_1` no atendimento individual, `co_dim_cbo` no procedimento) começa com 2231, 2251, 2252, 2253, 2235, 2234 ou 3222;
4. no atendimento individual, o atendimento pai (`co_fat_atd_ind` → `tb_fat_atendimento_individual.co_dim_tp_particip_cidadao`) é presencial: 1 ou 3;
5. o cidadão está no grupo de prontuários de uma Gestação carregada e a data (`co_dim_tempo`) está entre a DUM e a Data de referência.

Os registros que passam são agrupados por (Gestação, SIGTAP, dia): **cada trio é um Procedimento**. O trimestre é o da idade gestacional nessa data (glossário).

- **G:** os quatro agravos têm pelo menos um Procedimento com IG ≤ 13s6d (data − DUM ≤ 97 dias).
- **H:** sífilis e HIV têm pelo menos um Procedimento com IG ≥ 28s (data − DUM ≥ 196 dias).

### Lista de códigos (Dimensão Tipo de Procedimento)

| `codigo` (SIGTAP) | Códigos AB convertidos | `categoria` | `agravo` | `boaPratica` |
|---|---|---|---|---|
| 0214010040 | ABPG023 | Teste rápido | HIV | G e H |
| 0214010058 | ABPG024 | Teste rápido | HIV | G e H |
| 0214010279 | | Teste rápido | HIV | G e H |
| 0202030300 | ABEX018 | Exame laboratorial | HIV | G e H |
| 0213010500 | | Exame laboratorial | HIV | G e H |
| 0213010780 | | Exame laboratorial | HIV | G e H |
| 0214010074 | ABPG026 | Teste rápido | Sífilis | G e H |
| 0214010082 | | Teste rápido | Sífilis | G e H |
| 0214010252 | | Teste rápido | Sífilis | G e H |
| 0202031098 | | Exame laboratorial | Sífilis | G e H |
| 0202031110 | ABEX019 | Exame laboratorial | Sífilis | G e H |
| 0202031179 | | Exame laboratorial | Sífilis | G e H |
| 0214010104 | | Teste rápido | Hepatite B | G |
| 0214010236 | | Teste rápido | Hepatite B | G |
| 0202030784 | | Exame laboratorial | Hepatite B | G |
| 0202030970 | | Exame laboratorial | Hepatite B | G |
| 0213010208 | | Exame laboratorial | Hepatite B | G |
| 0214010090 | ABPG025 | Teste rápido | Hepatite C | G |
| 0214010309 | | Teste rápido | Hepatite C | G |
| 0202030059 | | Exame laboratorial | Hepatite C | G |
| 0202030679 | | Exame laboratorial | Hepatite C | G |

São 21 membros: os 22 SIGTAP do Quadro 07 da Nota menos o anti-HTLV. `categoria` = "Teste rápido" para o grupo 02.14 e "Exame laboratorial" para os grupos 02.02 e 02.13. `descricao` = `tb_dim_procedimento.ds_proced` do código SIGTAP. Os demais membros da dimensão são "Consulta de pré-natal" e "Atividade em saúde bucal" ([consultas-bucal.md](consultas-bucal.md)).

Volume na janela (antes da deduplicação): cerca de 63.700 registros de teste rápido e 22.600 avaliações de exame laboratorial (este último pelo transacional, [19](exames/19-exames-data-do-trimestre.md)).

## Mapeamento fonte→alvo (exames e testes)

| Atributo/fato | Fonte | Regra |
|---|---|---|
| Procedimento de exame/teste (FatoProcedimento) | `tb_fat_atd_ind_procedimentos` (`co_dim_procedimento_avaliado`), `tb_fat_proced_atend_proced` (`co_dim_procedimento`), `tb_dim_procedimento.co_proced`, `tb_dim_cbo.nu_cbo` | Regras acima. Uma linha por (Gestação, SIGTAP convertido, dia) |
| Ligação com a Gestação | `co_fat_cidadao_pec` → `tb_fat_cidadao_pec.co_cidadao` → `tb_prontuario.co_prontuario_grupo`; data `co_dim_tempo` → `tb_dim_tempo.dt_registro` | Igual à das consultas |
| Data do Procedimento (`dataKey`) | `co_dim_tempo` | Data do registro: o atendimento da avaliação, ou o dia do teste rápido |
| `trimestreGestacional` | `co_dim_tempo` − DUM | Convenção do glossário |
| Unidade do Procedimento | `co_dim_unidade_saude_1` (atendimento individual) ou `co_dim_unidade_saude` (procedimento) | Ainda não decidido: qual unidade vale quando o trio junta registros de duas fichas, e quantos nulos há. Fica para a especificação fonte→alvo |
| `codigo`, `descricao`, `categoria`, `agravo`, `boaPratica` (Tipo de Procedimento) | `tb_dim_procedimento` + tabela fixa acima | 21 membros de exame |
| `cumpreG` | Procedimentos de exame da Gestação | Os 4 agravos com IG ≤ 13s6d |
| `cumpreH` | Procedimentos de exame da Gestação | Sífilis e HIV com IG ≥ 28s |

## Limitações

- Os códigos SIGTAP de 2024 específicos para gestante que não estão na lista da Nota não contam (14 Gestações em G e 4 em H).
- A data do trimestre é a da avaliação: um exame coletado no fim do 1º trimestre e avaliado depois não conta para G (217 Gestações).
- A habilitação de CBO por SIGTAP (item 24-h da Nota) não é aplicada (ADR 0003).

## Arquivos

Todos com `inicio=2022-01-01`. As SQL repetem a base do `sql/profiling/08` (identidade, exclusões e fusão das Gestações) e usam o truque de desempenho do `sql/profiling/17`.

| Arquivo | Conteúdo | SQL |
|---|---|---|
| [exames/18-exames-fontes-e-regras.md](exames/18-exames-fontes-e-regras.md) | registros por fonte, classe de código e agravo; G/H em 7 cenários; agravo e trimestre; duplicidade entre fichas | `sql/profiling/18-exames-fontes-e-regras.sql` |
| [exames/19-exames-data-do-trimestre.md](exames/19-exames-data-do-trimestre.md) | G/H pela data da avaliação × da coleta (transacional); atraso coleta → avaliação | `sql/profiling/19-exames-data-do-trimestre.sql` |

A contagem de códigos em todas as fontes (inclusive `tb_fat_atd_ind_exames`, com 0 registros) foi feita com uma consulta ad hoc, sem Gestação, só para escolher as fontes.
