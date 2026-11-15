# Regras das boas práticas: seguir a Nota C3, com desvios conscientes

A referência é a Nota Metodológica C3 que a prefeitura nos passou (SEI nº 0054619475, jun/2026, em `guidance-docs/`). As regras de A, B, G, H e K seguem a Nota sempre que o backup do E-SUS permite. Nos pontos abaixo o DW se afasta da Nota, porque mede a qualidade do pré-natal **por Gestação no município**, não a nota de cada equipe calculada pelo Ministério. Por isso a Pontuação C3 parcial não é comparável aos resultados oficiais.

## O que segue a Nota (mudanças em relação à Entrega 1)

- **G/H:** contam testes rápidos realizados ou exames **avaliados**. Exame só solicitado não conta. Valem também farmacêutico (CBO 2234) e técnico/auxiliar de enfermagem e TACS (3222), além de médico e enfermeiro.
- **K:** vale a família CBO 3224 inteira, incluindo o auxiliar de saúde bucal, porque o filtro da Nota é pela família de 4 dígitos. Contam o atendimento odontológico individual e o procedimento individual (sem o consolidado).
- **A/B:** a consulta é um atendimento individual por médico ou enfermeiro, com problema/condição de gestação (CIAP-2/CID-10/ABP do item 24-f). Um registro que tenha só o SIGTAP de consulta não basta.
- **A e B:** só contam atendimentos de equipe eSF ou eAP (tipos 70 e 76, Quadro 02), identificada pelo INE da equipe do atendimento.
- **Todos:** CNS do profissional identificado, sem procedimento consolidado, dentro da janela da Gestação (DUM até o Desfecho ou até DUM + 294 dias). Códigos AB de exame são convertidos para o SIGTAP equivalente.
- **Fora da lista por regra:** a sorologia de hepatite B 02.02.03.063-6, que não está na lista da Nota, não conta para G.

## Desvios

- **Grão e denominador:** a Gestação é o registro de pré-natal do PEC, e a média é feita sobre todas as Gestações do município. Não há vínculo com equipe/INE, puérperas no denominador nem saídas por mudança de território, mudança de equipe ou óbito. Gestações identificadas só por CIAP/CID, sem registro de pré-natal, ficam fora.
- **Aborto:** a Nota interrompe o acompanhamento. O DW **mantém** a Gestação e registra o tipo de Desfecho num novo atributo `desfecho` da Dimensão Características da Gestação ("Parto", "Aborto", "Em curso", "Não informado"). As médias e proporções padrão (`mediaC3`, `propA` a `propK`) são calculadas só com `desfecho` "Parto" ou "Não informado", ou seja, excluindo "Aborto" e também "Em curso", porque a Gestação em curso ainda não podia cumprir B e H (isso substitui a flag de "gestação truncada" que o ADR 0001 deixava em aberto). Motivo: cerca de 5% das Gestações têm código de aborto, e até cerca de 10% terminam antes de 22 semanas (`docs/profiling/gestacoes-com-aborto.md`). Excluir na carga perderia volume relevante, e manter na média puxaria a pontuação para baixo de um jeito que parece falha de cuidado.
- **Regra do `desfecho`** (fixada no profiling de Gestação, `docs/profiling/gestacao.md`), aplicada em ordem, com a IG medida no Desfecho: (1) Desfecho com IG ≥ 22 semanas → "Parto", mesmo que haja código de aborto; (2) código de aborto do item 24-g no grupo de prontuários, entre a DUM e a Data de referência + 30 dias → "Aborto"; (3) Desfecho com IG < 22 semanas, mesmo sem código → "Aborto", seguindo a definição de aborto da OMS (perda antes de 22 semanas); (4) sem Desfecho e DUM + 294 depois da Data de corte → "Em curso"; (5) os demais casos (sem Desfecho e prazo vencido) → "Não informado". A partir de 2022, isso dá 955 Gestações com aborto (11,4%), 421 delas com código.
- **Só atendimentos presenciais (A, B e K):** a Nota conta consultas presenciais ou remotas. O DW carrega só as presenciais (forma de participação "presencial" ou não informada, porque o campo só existe desde out/2023). As remotas são cerca de 0,2% das consultas de pré-natal e tirariam só 15 Gestações de B, e tratá-las complicaria o ETL (`docs/profiling/consultas-bucal.md`).
- **B conta dias:** no máximo uma Consulta de pré-natal por Gestação por dia. A Nota não deduplica, mas 8,3% das consultas caem em dias repetidos, a maioria médico + enfermeiro na mesma ida da gestante. Sem a deduplicação, 295 Gestações a mais cumpririam B.
- **Equipe em K:** além de eSF e eAP (70/76), conta a equipe de saúde bucal (eSB, 71). Em São Carlos os profissionais de saúde bucal estão lotados em eSB, e o filtro da Nota ao pé da letra derrubaria K de 5.236 para 1.701 Gestações. O vínculo da eSB com uma eSF/eAP, que justificaria o filtro, não está no backup.
- **Fora de K:** a escuta inicial feita por profissional de saúde bucal (451 Gestações só teriam K por ela), porque não é atendimento odontológico, e a **atividade coletiva**, que a Nota inclui (Atividade 05/06, Práticas 02/04). Só 14 Gestações aparecem como participantes identificáveis, e só 1 delas não tem outra atividade em saúde bucal.
- **Anti-HTLV (02.02.03.031-8):** está na lista da Nota, mas fica fora do DW, porque não corresponde a nenhum agravo de G/H.
- **Habilitação de CBO por SIGTAP (item 24-h):** não é aplicada. Exigiria a tabela de compatibilidade do SIGTAP como fonte extra, e as listas de CBO de cada quadro já cobrem o essencial.
- **Trimestres e "até a 12ª semana":** a Nota não define as fronteiras. Por convenção do projeto, contando a idade gestacional em dias a partir da DUM até a data do registro: 1º trimestre ≤ 13s6d, 3º trimestre ≥ 28s, A ≤ 12s6d.

## Consequências

- O backup só tem registros de São Carlos, enquanto a Nota (item 4.4) aceita registros de qualquer lugar do país. Isso é uma limitação declarada, não uma regra.
- O profiling de consultas e saúde bucal (`docs/profiling/consultas-bucal.md`) confirmou que o tipo de equipe existe no banco e que quase nenhum participante de atividade coletiva é identificável. O critério "só SIGTAP" para consulta não foi medido: contaria atendimentos comuns de gestantes, e só 18 fichas de pré-natal na janela não têm código de gestação. O profiling de exames ainda mede o impacto dos exames só solicitados e da hepatite B com 02.02.03.063-6.
