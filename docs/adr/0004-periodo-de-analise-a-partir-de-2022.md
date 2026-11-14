# Período de análise: Gestações com Data de referência a partir de 2022

O PEC foi implantado aos poucos em São Carlos: o backup tem 233 consultas de pré-natal em 2018, 1.326 em 2019, 4.574 em 2020, 7.232 em 2021 e mais de 10 mil por ano a partir de 2022. Antes de 2022, uma pontuação baixa reflete o sistema ainda sem uso, não o cuidado. Por isso o DW só carrega as Gestações com **Data de referência ≥ 2022-01-01**, e todo profiling mede só esse período.

O corte é feito por Gestação, pela Data de referência (o Desfecho ou a DUM + 294 dias, o que vier primeiro). Os Procedimentos seguem a Gestação: uma Gestação que termina em fevereiro de 2022 leva junto as consultas e exames de 2021.

## Opções consideradas

- **DUM ≥ 2022-01-01:** a gestação inteira fica dentro do período maduro, mas as análises são por quadrimestre da Data de referência, e os quadrimestres de 2022 ficariam incompletos até cerca de outubro, porque faltariam as gestações com DUM em 2021. Resultaria em cerca de 7.300 Gestações em vez de cerca de 8.400.
- **Cortar também os Procedimentos em 2022:** zeraria artificialmente A e G das Gestações que terminam no início de 2022.

## Consequências

- O DW tem 8.399 Gestações (`docs/profiling/gestacao.md`). Ficam fora 2.406 Gestações com Data de referência anterior a 2022.
- As Gestações em curso com DUM a partir de março de 2026 têm Data de referência em 2027.
