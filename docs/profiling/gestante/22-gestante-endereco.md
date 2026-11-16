<!-- sql: sql/profiling/22-gestante-endereco.sql | parâmetros: inicio=2022-01-01 -->

| medida | n | pct |
|---|---|---|
| 01 Gestações | 8399 | 100.0 |
| 02 Atual: bairro nulo/vazio | 496 | 5.9 |
| 03 Atual: CEP nulo/vazio | 547 | 6.5 |
| 04 Atual: CEP sem 8 dígitos | 0 | 0.0 |
| 05 Atual: CEP fora de 13560-000..13579-999 (faixa de São Carlos) | 25 | 0.3 |
| 06 Atual: município = São Carlos | 7872 | 93.7 |
| 07 Atual: município nulo | 500 | 6.0 |
| 08 Atual: outro município | 27 | 0.3 |
| 09 Com revisão tl_cidadao até a Data de referência | 3558 | 42.4 |
| 10 ... bairro da revisão difere do atual (normalizado) | 2439 | 29.0 |
| 12 Revisões depois da Data de referência com 2+ bairros | 0 | 0.0 |
| 13 Com ficha domiciliar até a Data de referência | 456 | 5.4 |
| 14 ... bairro da ficha informado | 456 | 5.4 |
| 15 ... bairro da ficha difere do atual (normalizado, ambos informados) | 430 | 5.1 |
| 16 ... atual nulo e ficha informada | 26 | 0.3 |
