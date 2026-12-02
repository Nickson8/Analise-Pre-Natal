# Mudanças no relatório da Entrega 1

O que precisa mudar no relatório da Entrega 1 (`guidance-docs/Processamento_Analítico_de_Dados___Entrega_1.pdf`) para ele ficar de acordo com as decisões do projeto. Cada item indica a seção do relatório, o que mudar e a decisão de origem.

A regra de cada atributo para o ETL está consolidada em [`especificacao-etl.md`](especificacao-etl.md).

Status: **Pendente** = já decidido, falta reescrever o relatório. **Proposta** = ainda não decidido. **Aguarda profiling** = depende de uma medição.

Última atualização: 2026-11-27 (correções do monitor na Entrega 1: itens 4 a 6 da estrutura e item 1 revisado; antes, 2026-11-26, especificação do ETL: forma final do item 2; limitação de cadastros não unificados: item 28; normalização de bairros: itens 24 e 27; antes, profiling de unidades: itens 23 a 26; antes, profiling de Gestante: itens 3 da estrutura, 12, 21 e 22; antes, profiling de exames: itens 2, 3, 9, 12, 18 e 20, e profiling de consultas e saúde bucal: itens 2, 5 a 8, 12, 18 e 19).

---

## Mudanças no modelo (estrutura)

### 1. Atributo `desfecho` na Dimensão Características da Gestação — Pendente

- **Decisão:** aprovado em 2026-11-08 (ADR 0003).
- **Por quê:** a Gestação com aborto fica no DW, mas as análises padrão a excluem, como na Nota C3 ([ADR 0003](adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md)). Hoje o modelo não tem nenhum atributo que permita esse filtro. Cerca de 5% das Gestações têm código de aborto ([medição](profiling/gestacoes-com-aborto.md)), e elas quase sempre zeram em B, H e K.
- **O que mudar:**
  - **1.4.5:** novo atributo `desfecho` com os valores "Parto", "Aborto", "Em curso" e "Não informado". Como `faixaEtaria` sai da bugiganga (item 6), ela continua com 3 × 3 × 4 × 4 = 144 linhas, agora com `desfecho` no lugar de `faixaEtaria`.
  - **1.7:** nova linha na tabela com a regra do [profiling de Gestação](profiling/gestacao.md): Desfecho com IG ≥ 22 semanas → "Parto"; código de aborto da Nota C3 (item 24-g) entre a DUM e a Data de referência + 30 dias, ou Desfecho com IG < 22 semanas → "Aborto"; sem Desfecho e DUM + 294 depois da Data de corte → "Em curso"; demais → "Não informado".
  - **Figuras 1 e 3 e lista de atributos da seção 2.1:** incluir `desfecho`.
  - **1.5 (mediaC3, propA a propK):** dizer que, por padrão, essas medidas são calculadas só com as Gestações "Parto" e "Não informado", excluindo as com aborto e as em curso.

### 2. Povoamento da Dimensão Tipo de Procedimento — Pendente

- **Por quê:** o relatório trata todo Procedimento como um código do cadastro de procedimentos (SIGTAP). Pelas regras decididas, isso só vale para os testes e exames:
  - **Consulta de pré-natal** é um atendimento individual com CIAP/CID de gestação. Não tem código SIGTAP próprio.
  - **Atividade em saúde bucal (K)** vem de duas origens: atendimento odontológico individual e qualquer procedimento individual feito por profissional de saúde bucal. A atividade coletiva ficou fora ([profiling](profiling/consultas-bucal.md)). Não existe uma lista fechada de códigos.
- **O que mudar:**
  - **1.4.6 e 1.7 (`codigo`, `descricao`, `categoria`):** trocar "copiado do cadastro de procedimentos" por uma regra que cubra os membros que não são SIGTAP: "Consulta de pré-natal" e "Atividade em saúde bucal", com códigos SIGTAP só para exames.
  - **1.4.6 (`agravo`):** os exames são só os da lista da Nota, sem o anti-HTLV.
  - O profiling de consultas e saúde bucal já definiu os membros sem SIGTAP.
  - **Exames (decidido no [profiling de exames](profiling/exames.md)):** 21 membros, um por SIGTAP da lista da Nota sem o anti-HTLV. Os códigos AB (ABEX018/019, ABPG023 a 026) apontam para o membro do SIGTAP equivalente. `boaPratica` = "G e H" para sífilis e HIV, "G" para as hepatites. A `categoria` muda (item 20).
  - Forma final (decidida na [especificação do ETL](especificacao-etl.md), seção 5.6): 23 membros. Consulta de pré-natal e Atividade em saúde bucal têm `codigo` e `agravo` "Não se aplica", `categoria` "Consulta de pré-natal" e "Saúde bucal", `boaPratica` "A e B" e "K".

### 3. Dimensão Escolaridade: `escolaridade` ≤ `nivelEnsino`, `modalidade`, sem `concluido` — Pendente

- **Decisão:** aprovado em 2026-11-15 ([ADR 0006](adr/0006-dimensao-escolaridade-a-partir-da-lista-do-e-sus.md)).
- **Por quê:** o E-SUS não tem nível, modalidade e conclusão separados. Ele guarda um código só, de uma lista de 15 valores ("Ensino Fundamental 5ª a 8ª séries", "Ensino Médio EJA (Supletivo)"…). A conclusão só é conhecida no Ensino Fundamental ([profiling](profiling/gestante.md)).
- **O que mudar:**
  - **1.4.2:** novo atributo `escolaridade` (descrição do E-SUS ou "Não informado"), hierarquia `escolaridade` ≤ `nivelEnsino` (Nenhum, Fundamental, Médio, Superior, Não informado), `modalidade` (Regular, Especial, EJA, Não se aplica, Não informado). Tirar `concluido` e o parágrafo "Relacionamento entre atributos" que fala dele.
  - **1.7:** `escolaridade` copiado do cadastro do cidadão; `nivelEnsino` e `modalidade` derivados por tabela de-para (em `docs/profiling/gestante.md`); Creche, Pré-escola e Classe Alfabetizada → "Não informado". Tirar a linha de `concluido`.
  - **Figuras e lista de atributos da seção 2.1:** trocar `concluido` por `escolaridade`.

### 4. Fato `qtdProcedimentos` = 1 em FatoProcedimento — Pendente

- **Decisão:** correção do monitor na Entrega 1, 2026-11-27 ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)).
- **Por quê:** o monitor pediu que a tabela de fatos sem fato tenha um atributo criado como medida numérica aditiva que vale sempre 1, para que as consultas usem SOMA em vez de COUNT.
- **O que mudar:**
  - **1.3.2 (Fatos):** trocar "Não há medidas numéricas… obtidas pela contagem das linhas" por: o simples registro da ocorrência é o evento de interesse (tabela de fatos sem fato), e por isso a tabela tem um fato artificial `qtdProcedimentos`, que vale 1 em toda linha; a quantidade de procedimentos é a SOMA dele.
  - **1.5 (tabela FatoProcedimento):** `qtdProcedimentos` passa a ser **armazenado**, aditivo, valor constante 1, agregado por SOMA. `procPorGestacao` = SOMA(`qtdProcedimentos`) ÷ SOMA(`acompanhamento`). Em `qtdConsultas`, "contagem dos procedimentos" vira "soma de `qtdProcedimentos` dos procedimentos da categoria Consulta de pré-natal".
  - **1.7 (Fatos de FatoProcedimento):** `qtdProcedimentos`, fonte –, "Valor constante 1 por procedimento". `procPorGestacao`: "soma de qtdProcedimentos dividida pela soma de acompanhamento do mesmo grupo".
  - **2.2:** incluir `qtdProcedimentos` na Figura 2 e trocar a legenda ("uma tabela de fatos sem fato, com o fato contador qtdProcedimentos"). Tabela 11: `qtdProcedimentos` Aditivo, **SOMA**; `procPorGestacao` Não aditivo, SOMA de `qtdProcedimentos` ÷ SOMA de `acompanhamento`.
  - **2.3:** incluir `qtdProcedimentos` em FatoProcedimento na Figura 3.

### 5. Hierarquias completadas nas dimensões — Pendente

- **Decisão:** correção do monitor na Entrega 1, 2026-11-27 ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)).
- **Por quê:** o monitor pediu hierarquias com mais níveis (exemplo: cidade, estado e país em Localidade) e o mesmo nas outras dimensões que podem ser enriquecidas.
- **O que mudar:**
  - **1.4.3 Localidade Residencial:** novos atributos hierárquicos `cidade`, `estado` e `pais` (município, UF e país do endereço da residência, do cadastro da gestante no E-SUS). Hierarquia `bairro` ≤ `regiao` ≤ `cidade` ≤ `estado` ≤ `pais`. Para residência fora de São Carlos, `bairro` e `regiao` são "Outro município" (item 21), e cidade, estado e país são os reais. Os distritos de Água Vermelha e Santa Eudóxia, que o E-SUS cadastra como municípios, contam como São Carlos. Reescrever o "Relacionamento entre atributos".
  - **1.4.4 Unidade:** novos atributos `cidadeUnidade`, `estadoUnidade`, `paisUnidade` (hierarquia `bairroUnidade` ≤ `regiaoUnidade` ≤ `cidadeUnidade` ≤ `estadoUnidade` ≤ `paisUnidade`) e `nivelAtencao` ("Atenção primária" para UBS e USF, "Atenção especializada" para as demais), formando uma segunda hierarquia `tipoUnidade` ≤ `nivelAtencao`. Hoje: 35 unidades de atenção primária e 4 de atenção especializada (Ambulatório Materno Infantil, Centro de Atendimento a Infecções Crônicas, CAPS AD, Centro Municipal de Especialidades).
  - **1.4.2 Escolaridade:** além do item 3, novo atributo `educacao` ("Educação básica" para Fundamental e Médio, "Educação superior", "Nenhuma", "Não informado"), da LDB (art. 21). Hierarquia `escolaridade` ≤ `nivelEnsino` ≤ `educacao`; `modalidade` é descritivo.
  - **1.4.6 Tipo de Procedimento:** novo atributo `grupo` ("Consulta de pré-natal", "Exame ou teste", "Saúde bucal"). Hierarquia `descricao` ≤ `categoria` ≤ `grupo` (Teste rápido e Exame laboratorial, do item 20, ficam em "Exame ou teste").
  - **1.4.1 Data:** não muda (já tem cinco níveis).
  - **1.6:** na Fonte 1, dizer que as tabelas de município, UF e país do E-SUS também são usadas. Na Fonte 2, que o município do CNES (`CO_MUNICIPIO_GESTOR`) é casado com o código IBGE do E-SUS.
  - **1.7:** novas linhas: `cidade`, `estado`, `pais` (E-SUS, "Derivado do município do endereço da residência registrada para a gestação, pelas tabelas de município, UF e país do E-SUS"); `cidadeUnidade`, `estadoUnidade`, `paisUnidade` (CNES, E-SUS, Integra = Sim, "Derivado do município do cadastro da unidade no CNES, casado pelo código IBGE"); `nivelAtencao` (E-SUS, CNES, "Derivado de tipoUnidade"); `educacao` ("Derivado de nivelEnsino"); `grupo` ("Derivado da categoria").
  - **2.1, 2.2 e 2.3:** novos atributos nas Figuras 1 a 3 e nas listas "Atributos e hierarquias das dimensões" com as hierarquias acima.

### 6. Dimensão Faixa Etária — Pendente

- **Decisão:** correção do monitor na Entrega 1, 2026-11-27 ([ADR 0011](adr/0011-correcoes-do-monitor-na-entrega-1.md)).
- **Por quê:** o monitor pediu que a faixa etária seja uma tabela de dimensão, e não um atributo da bugiganga.
- **O que mudar:**
  - **Nova seção 1.4.x Dimensão Faixa Etária:** representa a idade da gestante na data de referência da gestação. Atributos: `faixaKey` (chave), `idade` ("10 anos" a "55 anos"), `faixaQuinquenal` ("10 a 14 anos", …, "45 a 49 anos", "50 a 55 anos") e `faixaEtaria` ("Até 19 anos", "20 a 34 anos", "35 anos ou mais"), todos hierárquicos: `idade` ≤ `faixaQuinquenal` ≤ `faixaEtaria`. Um membro por idade de 10 a 55 anos, mais "Não informado" (47 linhas). Mover para cá o parágrafo de 1.4.5 que explica por que a idade não é atributo de uma dimensão da gestante (ela varia entre as gestações da mesma mulher, então o membro é escolhido por gestação).
  - **1.4.5:** tirar `faixaEtaria` da tabela e do texto; a bugiganga fica com `planejamento`, `risco`, `tipoGravidez` e `desfecho` (item 1), 144 linhas. A frase de abertura deixa de falar da faixa etária.
  - **1.3.1 e 1.3.3 (Dimensões):** incluir Faixa Etária.
  - **1.5 (`idadeDesfecho`):** "Sua faixa é armazenada no atributo faixaEtaria da dimensão Características da Gestação" → "define o membro da dimensão Faixa Etária".
  - **1.7:** novo bloco "Dimensão Faixa Etária": `faixaKey` (Data Warehouse, chave artificial); `idade`, `faixaQuinquenal`, `faixaEtaria` (gerados, um membro por idade); e, nos fatos, `faixaKey` = membro da `idadeDesfecho`, "Não informado" quando a data de nascimento é ausente ou a idade fica fora de 10 a 55 (item 22). Tirar a linha `faixaEtaria` de Características da Gestação.
  - **2.1:** nova dimensão e `faixaKey (FK)` em FatoAcompanhamento na Figura 1; tirar `faixaEtaria` de Características da Gestação; acrescentar Faixa Etária à lista de atributos e hierarquias.
  - **2.3:** idem na Figura 3; nova linha na Tabela 12 (matriz de barramento): Faixa Etária só em FatoAcompanhamento.
  - **3.3 e 3.4:** "atributo faixaEtaria da dimensão Características da Gestação" → "dimensão Faixa Etária". A consulta 3 pode citar o drill-down de `faixaEtaria` para `faixaQuinquenal`.

---

## Mudanças de regra e de texto (sem mudar a estrutura)

| # | Seção do relatório | Como está | Como deve ficar | Status |
|---|---|---|---|---|
| 3 | Tabela 1 (G, H); 1.3.2; 1.5 e 1.7 (`cumpreG`, `cumpreH`) | "testes rápidos ou exames" | "testes rápidos realizados ou **exames avaliados**". Exame só solicitado não conta (custo medido: 1.040 Gestações em G, 800 em H, [profiling](profiling/exames.md)). | Pendente |
| 4 | 1.2 (P2), profissionais considerados | Consultas por médico ou enfermeiro, saúde bucal por cirurgião-dentista ou técnico de saúde bucal | Exames: médico, enfermeiro, **farmacêutico** e **técnico/auxiliar de enfermagem** (inclui TACS). Saúde bucal: cirurgião-dentista ou **técnico/auxiliar** de saúde bucal. | Pendente |
| 5 | 1.2 (P2), 1.5 e 1.7 (`qtdConsultas`) | "consultas registradas por médico ou enfermeiro" | Consulta de pré-natal = atendimento individual **presencial** por médico ou enfermeiro com problema/condição de gestação (CIAP-2/CID-10). Um registro só com o código de procedimento de consulta não conta. | Pendente |
| 6 | 1.2 (P2), 1.5 e 1.7 (`qtdConsultas`, `cumpreK`) | Sem restrição de equipe | Consultas só contam se o atendimento for de equipe eSF ou eAP. Saúde bucal conta em eSF, eAP ou **eSB** (desvio da Nota: em São Carlos, os profissionais de saúde bucal estão em eSB) | Pendente |
| 7 | 1.5 e 1.7 (`qtdConsultas`, `cumpreB`) | Conta todas as consultas | Conta **dias com consulta**: no máximo uma Consulta de pré-natal por Gestação por dia (8,3% das consultas caem em dias repetidos, a maioria médico + enfermeiro) | Pendente |
| 8 | Tabela 1 (K); 1.2 (P2); 1.7 (`cumpreK`) | "atividade em saúde bucal" | Atendimento odontológico individual presencial ou procedimento individual por cirurgião-dentista ou técnico/auxiliar de saúde bucal. Não contam a escuta inicial nem a atividade coletiva (só 14 Gestações aparecem como participantes) | Pendente |
| 9 | 1.4.1 (papel da Data em FatoProcedimento); 1.4.7 | "data em que o procedimento foi realizado" | Para exames avaliados, a data é a do **registro da avaliação**, não a da coleta (a avaliação vem em mediana 17 dias depois; pela coleta, G teria +217 Gestações e H −99, [profiling](profiling/exames.md)) | Pendente |
| 10 | 1.4.7 (trimestres); 1.5 (`cumpreA`) | "convenção obstétrica usual" | Mantém os valores e acrescenta que a Nota C3 não define as fronteiras dos trimestres nem se "até a 12ª semana" inclui 12s6d. É uma convenção do projeto. | Pendente |
| 11 | 1.2 (P1), parágrafo da pontuação C3 parcial | Não comparável porque só 5 de 11 práticas são modeladas | Acrescentar outros dois motivos: o denominador é outro (Gestações do município, não gestantes e puérperas por equipe, sem saídas por território ou óbito), e o backup só tem registros de São Carlos, enquanto a Nota aceita registros do país todo | Pendente |
| 12 | Nova seção de limitações (ou 1.6) | — | Listar o que não reproduzimos da Nota: habilitação de CBO por procedimento SIGTAP, anti-HTLV fora do DW, sorologia de hepatite B 02.02.03.063-6 (fora da lista da Nota), códigos SIGTAP de 2024 para gestante que a lista da Nota não cita (+14 Gestações em G), consultas e atividades remotas, atividade coletiva de saúde bucal, eSB aceita em K. Também: escolaridade nula em 46,6% das Gestações (a análise P3 fica restrita às demais) | Pendente |

| 13 | 1.1 ou 1.2 (escopo); 1.7 | Sem recorte temporal | O DW cobre as Gestações com Data de referência a partir de 2022-01-01, porque antes disso o PEC estava em implantação em São Carlos ([ADR 0004](adr/0004-periodo-de-analise-a-partir-de-2022.md)) | Pendente |
| 14 | 1.4.7 e 1.7 (`idGestacao`) | "Copiado diretamente do campo co_seq_pre_natal" | "Copiado do campo co_unico_pre_natal (o co_seq_pre_natal do registro original). Cópias criadas pela unificação de cidadãos contam uma vez, e registros duplicados da mesma gravidez (DUMs a até 30 dias) são fundidos" ([ADR 0005](adr/0005-identidade-da-gestacao.md)) | Pendente |
| 15 | 1.4.1 (papel da Data em FatoAcompanhamento); 1.7 (`dataKey`) | "a data do desfecho ou, enquanto não houver desfecho registrado, a data em que a gestação completa 294 dias" | "o Desfecho ou a DUM + 294 dias, o que vier primeiro". O Desfecho é registrado com atraso em cerca de 9% das Gestações (depois de 42 semanas) | Pendente |
| 16 | 1.7 (`acompanhamento`) e nova seção de limitações | "1 por gestação acompanhada, encerrada ou em curso" | Ficam fora da carga as Gestações sem DUM (registros retroativos), com Desfecho antes da DUM e as da mesma pessoa com janelas sobrepostas e DUMs a mais de 30 dias (61 a partir de 2022) | Pendente |
| 17 | 1.4.5 e 1.7 (`planejamento`, `risco`, `tipoGravidez`) | "convertido para Sim ou Não"; "Alto risco ou Risco habitual"; "Copiado do registro de pré-natal" | Valores vindos da cópia do cidadão ativo. `tipoGravidez` "Ignorada" vira "Não informado", e "Dupla / Gemelar" vira "Gemelar". `risco` nunca é nulo no PEC: 0 significa "não marcado como alto risco" | Pendente |
| 18 | 1.2 (P2), Tabela 1 (A, B, K), 1.7 | "consultas presenciais ou remotas" (texto da Nota) | O DW só carrega atendimentos **presenciais**, inclusive para exames avaliados (G/H). As remotas são ~0,2% das consultas de pré-natal e ficam fora para simplificar o ETL ([profiling](profiling/consultas-bucal.md)); em G/H mudam 1 Gestação | Pendente |
| 19 | 1.7 (FatoProcedimento: ligação com a Gestação) | Não diz como o Procedimento chega à Gestação | Pela Gestante (todos os prontuários unificados dela) e pela data, entre a DUM e a Data de referência. Não há chave direta entre o atendimento e o pré-natal para todos os casos | Pendente |
| 20 | 1.4.6 (`categoria`) e 1.7 | Consulta de pré-natal, Exame ou Saúde bucal | Consulta de pré-natal, **Teste rápido**, **Exame laboratorial** ou Saúde bucal. A categoria sai do grupo SIGTAP (02.14 = teste rápido; 02.02 e 02.13 = laboratorial). Também em 1.7, para exames: **um Procedimento por Gestação, SIGTAP e dia** (o mesmo teste costuma vir em duas fichas, 29% dos registros) ([profiling](profiling/exames.md)) | Pendente |
| 21 | 1.4.3 e 1.7 (`cep`, `bairro`, `regiao`) | "último endereço do cadastro da gestante no E-SUS registrado até a data de referência"; membros "Não informado" e "Não mapeado" | Mantém a regra e diz de onde vem: o cadastro só guarda o endereço atual, e o endereço na Data de referência é lido da **auditoria do cadastro** (`ta_cidadao`), com o atual quando não há registro anterior (4,1%). Em 19,3% das Gestações o bairro na Data de referência difere do atual. Novo membro **"Outro município"** (bairro e região) para residência fora de São Carlos (0,4%; os distritos contam como São Carlos) ([profiling](profiling/gestante.md)) | Pendente |
| 22 | 1.7 (`idadeDesfecho`, `faixaEtaria`) | "Não informado" quando a data de nascimento é ausente | Também quando a idade na Data de referência fica fora de 10 a 55 anos (3 Gestações; a data de nascimento nunca é ausente) | Pendente |
| 23 | 1.4.4 e 1.7 (`tipoUnidade`) | "Copiado do cadastro da unidade" (UBS, USF, UPA etc.) | **Derivado**: "UBS" ou "USF" pelo prefixo do nome da unidade no E-SUS; as demais recebem a descrição do tipo CNES. O tipo cadastrado (CNES e PEC) é "Centro de Saúde/Unidade Básica" para todas as UBS e USF ([ADR 0007](adr/0007-dimensao-unidade-tipo-e-bairro.md)) | Pendente |
| 24 | 1.7 (`bairroUnidade`) | Fonte CNES, "Copiado do cadastro da unidade" | Bairro do CNES na grafia canônica do de-para de bairros. Os nomes cortados em 20 caracteres pelo CNES (7 das 39 unidades) são completados por ele ([ADR 0007](adr/0007-dimensao-unidade-tipo-e-bairro.md), [ADR 0010](adr/0010-bairros-por-de-para-manual.md)) | Pendente |
| 25 | 1.6 (Fonte 2: CNES) | Base de 2,9 GB, "atualizada mensalmente" | Dizer que o DW usa uma **competência fixa, 202609**, e só o recorte de São Carlos (código DATASUS 354890) do arquivo de estabelecimentos e da tabela de tipos de unidade ([profiling](profiling/unidades.md)) | Pendente |
| 26 | 1.4.4 e 1.7 (Dimensão Unidade; `unidadeKey` nos fatos) | Não diz quais unidades entram nem o que fazer com empates e ausências | A dimensão só tem as unidades que aparecem nos fatos (39 hoje) mais o membro "Não informado", usado em FatoAcompanhamento quando a Gestação não tem Consulta de pré-natal (cerca de 31, 0,4%). Quando o mesmo dia tem registros em unidades diferentes, vale o atendimento individual antes da Ficha de Procedimentos e, na mesma ficha, o primeiro registro gravado. Uma unidade sem par no CNES fica com endereço "Não informado" (nenhuma hoje) ([profiling](profiling/unidades.md)) | Pendente |
| 27 | 1.4.3, 1.4.4 e 1.7 (`bairro`, `regiao`, `regiaoUnidade`); 1.6 (Fonte 3); nova seção de limitações | `regiao` "derivada do bairro" pela lista do Relatório Anual; "Não mapeado" quando não há correspondência | Diz como: um **de-para manual versionado** (grafia → bairro canônico do DNE → região), sem casamento aproximado; os distritos vão pelo **CEP** (13578 → Região 8, 13579 → Região 9); a lista é a dos Relatórios Anuais da Ouvidoria de **2025 e 2024** (acrescentar o de 2024 na bibliografia). As mesmas regras valem para a unidade; quando o nome dela não tem par, vale o bairro do DNE para o CEP da unidade. Limitação: 5,2% das Gestações de São Carlos com bairro e 2 das 39 unidades ficam "Não mapeado" (Vila Izabel, área rural) ([ADR 0010](adr/0010-bairros-por-de-para-manual.md), [profiling](profiling/bairros.md)) | Pendente |
| 28 | Nova seção de limitações | — | A mesma mulher pode ter dois cadastros no E-SUS que nunca foram unificados. Nesse caso, uma Gestante aparece como duas, ou Procedimentos registrados no outro cadastro não se ligam à Gestação e as boas práticas ficam subestimadas. O DW só trata os cadastros já unificados no PEC e as Gestações duplicadas da mesma pessoa ([ADR 0005](adr/0005-identidade-da-gestacao.md)). O volume não foi medido, porque o Staging não tem nomes nem documentos | Pendente |

---

## O que não muda

A dimensão Data ganhou trimestre, semestre e data completa no formato DD/MM/AAAA.

Os grãos, as duas tabelas de fatos, as dimensões degeneradas e as operações OLAP das consultas da seção 3. Localidade Residencial e Unidade mantêm os atributos da Entrega 1 e ganham os do item 5; mudam também as regras dos itens 21 e 23 a 27. A referência [2] já aponta para a versão vigente da Nota C3 (SEI 0054619475), a mesma que a prefeitura passou.
