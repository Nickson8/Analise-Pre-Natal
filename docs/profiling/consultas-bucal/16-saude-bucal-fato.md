<!-- sql: sql/profiling/16-saude-bucal-fato.sql | parâmetros: inicio=2022-01-01 -->

| medida | valor | n |
|---|---|---|
| 01 fato: registros por origem e tipo de ficha | fato_odonto / ficha 5 | 490 |
| 01 fato: registros por origem e tipo de ficha | fato_odonto / ficha 9 | 16535 |
| 01 fato: registros por origem e tipo de ficha | fato_proc / ficha 9 | 131 |
| 02 fato: Gestações com >= 1 | fato_odonto | 5222 |
| 02 fato: Gestações com >= 1 | fato_proc | 107 |
| 03 fato: Gestações com >= 1, por filtro de equipe | 1 sem filtro | 5236 |
| 03 fato: Gestações com >= 1, por filtro de equipe | 2 eSF/eAP (70/76) | 1701 |
| 03 fato: Gestações com >= 1, por filtro de equipe | 3 eSF/eAP/eSB (70/71/76) | 5186 |
| 04 fato: Gestações com >= 1, sem ASB | total | 4838 |
| 05 fato × transacional (sem escuta inicial) | nos dois | 4770 |
| 05 fato × transacional (sem escuta inicial) | só fato | 466 |
| 05 fato × transacional (sem escuta inicial) | só transacional | 16 |
