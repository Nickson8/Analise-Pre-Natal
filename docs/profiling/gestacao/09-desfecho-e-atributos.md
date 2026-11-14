<!-- sql: sql/profiling/09-gestacao-desfecho-e-atributos.sql | parâmetros: data_corte=2026-05-12, inicio=2022-01-01 -->

| atributo | valor | gestacoes | pct | media_consultas |
|---|---|---|---|---|
| 1 desfecho | Parto, Desfecho entre 22 e 42 semanas | 5426 | 64.6 | 8.4 |
| 1 desfecho | Em curso, sem Desfecho e DUM + 294 depois da Data de corte | 839 | 10.0 | 5.3 |
| 1 desfecho | Parto, Desfecho depois de 42 semanas (fim limitado a DUM + 294) | 751 | 8.9 | 7.0 |
| 1 desfecho | Aborto, Desfecho antes de 22 semanas sem código | 534 | 6.4 | 2.6 |
| 1 desfecho | Aborto, com código de aborto | 421 | 5.0 | 2.0 |
| 1 desfecho | Não informado, sem Desfecho e DUM + 294 já vencida | 370 | 4.4 | 5.1 |
| 1 desfecho | Parto, apesar de código de aborto | 58 | 0.7 | 6.6 |
| 2 risco | Risco habitual | 6266 | 74.6 | 6.5 |
| 2 risco | Alto risco | 2133 | 25.4 | 8.8 |
| 3 planejamento | Não | 4167 | 49.6 | 7.8 |
| 3 planejamento | Sim | 2272 | 27.1 | 8.2 |
| 3 planejamento | Não informado | 1960 | 23.3 | 4.3 |
| 4 tipoGravidez | Única | 5854 | 69.7 | 8.2 |
| 4 tipoGravidez | Não informado | 2476 | 29.5 | 4.4 |
| 4 tipoGravidez | Gemelar | 66 | 0.8 | 6.9 |
| 4 tipoGravidez | Tripla ou mais | 3 | 0.0 | 3.0 |
