<!-- sql: sql/profiling/08-gestacao-universo.sql | parâmetros: inicio=2022-01-01 -->

| etapa | gestacoes | tratamento |
|---|---|---|
| 01 Linhas de tb_pre_natal (cópias incluídas) | 9888 | ponto de partida |
| 02 Gestações distintas (co_unico_pre_natal) | 9368 | grão da Gestação |
| 03 Gestações com cópias de unificação | 490 | uma linha por Gestação; atributos da cópia no cidadão ativo |
| 04 Gestações com cópias divergentes | 247 | vale a cópia no cidadão ativo |
| 05 Sem DUM | 825 | excluída |
| 06 Desfecho antes da DUM | 8 | excluída |
| 07 Componentes de Gestações sobrepostas com DUMs a até 30 dias | 74 | fundidas numa Gestação |
| 08 Gestações absorvidas pela fusão | 75 | somem; consultas e Desfecho vão para a Gestação fundida |
| 09 Gestações sobrepostas com DUMs a mais de 30 dias | 61 | excluídas (o componente inteiro) |
| 10 Gestações carregadas | 8399 | universo do DW |
