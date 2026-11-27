-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_localidade (municípios), inteira. Sem dado pessoal. Hierarquia cidade ≤ estado ≤ país (ADR 0011).
select co_localidade, co_uf, no_localidade, co_ibge
  from tb_localidade
 order by co_localidade
