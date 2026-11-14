# Identidade da Gestação: `co_unico_pre_natal`, cópia do cidadão ativo e fusão de duplicatas

A Entrega 1 identificava a Gestação por `tb_pre_natal.co_seq_pre_natal`. O profiling mostrou que isso conta a mesma gravidez mais de uma vez. Quando o PEC unifica cidadãos, ele **copia** o pré-natal para o prontuário de cada membro do grupo (`tb_prontuario.co_prontuario_grupo`). Todas as cópias mantêm o mesmo `co_unico_pre_natal`, que é o `co_seq_pre_natal` da linha original, e as consultas (`tb_atend_prof_pre_natal`) já se ligam por ele. Decidimos:

- **A Gestação é `co_unico_pre_natal`.** Como esse valor é o `co_seq_pre_natal` da linha original, `idGestacao` continua sendo um `co_seq_pre_natal`.
- **Os atributos vêm da cópia que está no cidadão ativo** (`tb_cidadao.st_ativo = 1`). Em todo grupo existe exatamente uma cópia assim. A original sempre fica no cidadão inativo, e em 247 Gestações (a partir de 2022) as cópias divergem, com a última edição costumando estar na cópia ativa. Sem cópia ativa (46 casos no backup todo), vale a original.
- **As Gestações da mesma pessoa com janelas sobrepostas** (mesmo grupo de prontuários, uma começando antes do fim da outra) formam um componente. Se todos os pares do componente têm DUMs a até 30 dias uma da outra, é a mesma gravidez aberta duas vezes, e o componente vira **uma Gestação**: a de menor `co_unico_pre_natal`, com a DUM e os atributos dela, o Desfecho dela (ou o mais antigo dos outros, se ela não tiver) e as consultas de todas. Se algum par está a mais de 30 dias, não há como saber qual registro está certo, e **o componente inteiro fica fora da carga**.
- **Ficam fora da carga** as Gestações sem DUM, que são registros retroativos quase sempre sem consultas, e as com Desfecho anterior à DUM.

## Opções consideradas

- **Manter `co_seq_pre_natal`:** 490 Gestações do período apareceriam duas a quatro vezes, com as mesmas consultas, e a mesma gravidez seria contada para duas mulheres.
- **Usar a cópia original:** é a que fica no cidadão inativo, e muitas vezes está desatualizada.
- **Manter separadas as Gestações sobrepostas:** cada uma ficaria com parte das consultas, o que derruba B, e os exames da janela comum seriam contados nas duas.

## Consequências

- O funil está em `docs/profiling/gestacao.md`: a partir de 2022 são 9.368 Gestações distintas, das quais 825 ficam fora por não terem DUM, 8 por Desfecho antes da DUM, 75 são absorvidas pela fusão (74 componentes) e 61 ficam fora por sobreposição. Restam 8.399 Gestações.
- O ETL precisa da mesma regra de componente, já que os Procedimentos de uma Gestação absorvida passam para a Gestação fundida. As Gestações excluídas por sobreposição são uma limitação declarada.
- Fica de fora a duplicidade entre cidadãos que nunca foram unificados no PEC, que não dá para detectar só com agregados.
