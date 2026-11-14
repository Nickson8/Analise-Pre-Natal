# Mudanças no relatório da Entrega 1

O que precisa mudar no relatório da Entrega 1 (`guidance-docs/Processamento_Analítico_de_Dados___Entrega_1.pdf`) para ele ficar de acordo com as decisões do projeto. Cada item indica a seção do relatório, o que mudar e a decisão de origem.

Status: **Pendente** = já decidido, falta reescrever o relatório. **Proposta** = ainda não decidido. **Aguarda profiling** = depende de uma medição.

Última atualização: 2026-11-08 (decisões do ADR 0003; atributo `desfecho` aprovado).

---

## Mudanças no modelo (estrutura)

### 1. Atributo `desfecho` na Dimensão Características da Gestação — Pendente

- **Decisão:** aprovado em 2026-11-08 (ADR 0003).
- **Por quê:** a Gestação com aborto fica no DW, mas as análises padrão a excluem, como na Nota C3 ([ADR 0003](adr/0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md)). Hoje o modelo não tem nenhum atributo que permita esse filtro. Cerca de 5% das Gestações têm código de aborto ([medição](profiling/gestacoes-com-aborto.md)), e elas quase sempre zeram em B, H e K.
- **O que mudar:**
  - **1.4.5:** novo atributo `desfecho` com os valores "Parto", "Aborto", "Em curso" e "Não informado". A tabela bugiganga passa de 3 × 3 × 4 × 4 = 144 para 576 linhas.
  - **1.7:** nova linha na tabela, com a regra "Derivado dos problemas/condições do prontuário com código de aborto da Nota C3 (item 24-g)". O critério exato é definido no profiling de Gestação.
  - **Figuras 1 e 3 e lista de atributos da seção 2.1:** incluir `desfecho`.
  - **1.5 (mediaC3, propA a propK):** dizer que, por padrão, essas medidas são calculadas excluindo as Gestações com aborto.

### 2. Povoamento da Dimensão Tipo de Procedimento — Aguarda profiling

- **Por quê:** o relatório trata todo Procedimento como um código do cadastro de procedimentos (SIGTAP). Pelas regras decididas, isso só vale para os testes e exames:
  - **Consulta de pré-natal** é um atendimento individual com CIAP/CID de gestação. Não tem código SIGTAP próprio.
  - **Saúde bucal (K)** vem de três origens: atendimento odontológico individual, qualquer procedimento feito por profissional de saúde bucal e atividade coletiva. Não existe uma lista fechada de códigos.
- **O que mudar:**
  - **1.4.6 e 1.7 (`codigo`, `descricao`, `categoria`):** trocar "copiado do cadastro de procedimentos" por uma regra que cubra os membros que não são SIGTAP. Por exemplo: um membro "Consulta de pré-natal" e membros por origem em K, com códigos SIGTAP só para exames.
  - **1.4.6 (`agravo`):** os exames são só os da lista da Nota, sem o anti-HTLV.
  - Os profilings "Consultas e saúde bucal" e "Especificação fonte→alvo" definem a forma final.

---

## Mudanças de regra e de texto (sem mudar a estrutura)

| # | Seção do relatório | Como está | Como deve ficar | Status |
|---|---|---|---|---|
| 3 | Tabela 1 (G, H); 1.3.2; 1.5 e 1.7 (`cumpreG`, `cumpreH`) | "testes rápidos ou exames" | "testes rápidos realizados ou **exames avaliados**". Exame só solicitado não conta. | Pendente |
| 4 | 1.2 (P2), profissionais considerados | Consultas por médico ou enfermeiro, saúde bucal por cirurgião-dentista ou técnico de saúde bucal | Exames: médico, enfermeiro, **farmacêutico** e **técnico/auxiliar de enfermagem** (inclui TACS). Saúde bucal: cirurgião-dentista ou **técnico/auxiliar** de saúde bucal. | Pendente |
| 5 | 1.2 (P2), 1.5 e 1.7 (`qtdConsultas`) | "consultas registradas por médico ou enfermeiro" | Consulta de pré-natal = atendimento individual por médico ou enfermeiro com problema/condição de gestação (CIAP-2/CID-10). Um registro só com o código de procedimento de consulta não conta. | Pendente |
| 6 | 1.2 (P2), 1.5 e 1.7 (`qtdConsultas`, `cumpreK`) | Sem restrição de equipe | Consultas e saúde bucal só contam se o profissional estiver em equipe eSF ou eAP | Aguarda profiling (o banco guarda o tipo de equipe?) |
| 7 | 1.5 e 1.7 (`qtdConsultas`) | Conta todas as consultas | Talvez limitar a uma consulta por Gestante por dia | Aguarda profiling (volume de duplicatas) |
| 8 | Tabela 1 (K); 1.2 (P2); 1.7 (`cumpreK`) | "atividade em saúde bucal" | Inclui atividades coletivas de saúde bucal em que a gestante participou | Aguarda profiling (participantes identificáveis?) |
| 9 | 1.4.1 (papel da Data em FatoProcedimento); 1.4.7 | "data em que o procedimento foi realizado" | Para exames avaliados, a data é a do **registro da avaliação**, não a da coleta | Pendente |
| 10 | 1.4.7 (trimestres); 1.5 (`cumpreA`) | "convenção obstétrica usual" | Mantém os valores e acrescenta que a Nota C3 não define as fronteiras dos trimestres nem se "até a 12ª semana" inclui 12s6d. É uma convenção do projeto. | Pendente |
| 11 | 1.2 (P1), parágrafo da pontuação C3 parcial | Não comparável porque só 5 de 11 práticas são modeladas | Acrescentar outros dois motivos: o denominador é outro (Gestações do município, não gestantes e puérperas por equipe, sem saídas por território ou óbito), e o backup só tem registros de São Carlos, enquanto a Nota aceita registros do país todo | Pendente |
| 12 | Nova seção de limitações (ou 1.6) | — | Listar o que não reproduzimos da Nota: habilitação de CBO por procedimento SIGTAP, anti-HTLV fora do DW, sorologia de hepatite B 02.02.03.063-6 (fora da lista da Nota) | Pendente |

---

## O que não muda

Os grãos, as duas tabelas de fatos, as dimensões Data, Escolaridade, Localidade Residencial e Unidade, as dimensões degeneradas e as consultas da seção 3. A referência [2] já aponta para a versão vigente da Nota C3 (SEI 0054619475), a mesma que a prefeitura passou.
