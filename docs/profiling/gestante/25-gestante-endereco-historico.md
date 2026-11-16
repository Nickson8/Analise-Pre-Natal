<!-- sql: sql/profiling/25-gestante-endereco-historico.sql | parâmetros: inicio=2022-01-01 -->

| medida | n |
|---|---|
| 01 Com revisão até a Data de referência | 3558 |
| 02 ... bairro da revisão nulo, atual preenchido | 737 |
| 03 ... bairro da revisão preenchido, atual nulo | 162 |
| 04 ... ambos preenchidos e iguais | 1064 |
| 05 ... ambos preenchidos e diferentes (mudança) | 1545 |
| 06 ... ambos nulos | 50 |
| 07 ... CEP ambos preenchidos e diferentes | 1734 |
| 08 Revisões de tl_cidadao das Gestantes (total) | 18861 |
| 09 ... com bairro nulo | 5399 |
| 10 Primeira revisão (AAAAMM) | 201507 |
| 11 Última revisão (AAAAMM) | 202101 |
