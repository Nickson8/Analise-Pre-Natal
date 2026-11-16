<!-- sql: sql/profiling/26-gestante-endereco-auditoria.sql | parâmetros: inicio=2022-01-01 -->

| medida | n | pct |
|---|---|---|
| 01 Gestações | 8399 | 100.0 |
| 02 Com linha de auditoria até a Data de referência | 8054 | 95.9 |
| 03 ... bairro igual ao atual | 5872 | 69.9 |
| 04 ... bairro diferente do atual (ambos preenchidos) | 1621 | 19.3 |
| 05 ... bairro nulo na auditoria, atual preenchido | 94 | 1.1 |
| 06 ... bairro preenchido na auditoria, atual nulo | 365 | 4.3 |
| 07 ... bairro nulo nas duas | 102 | 1.2 |
| 08 ... CEP diferente do atual (ambos preenchidos) | 1898 | 22.6 |
| 09 ... município São Carlos na auditoria | 7806 | 92.9 |
| 10 ... outro município na auditoria | 40 | 0.5 |
| 11 ... município nulo na auditoria | 208 | 2.5 |
| 12 Sem auditoria até a Data de referência: bairro atual nulo | 29 | 0.3 |
