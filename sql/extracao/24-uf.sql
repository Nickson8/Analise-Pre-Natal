-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_uf, inteira. Sem dado pessoal. Hierarquia cidade ≤ estado ≤ país (ADR 0011).
select co_uf, co_pais, sg_uf, no_uf
  from tb_uf
 order by co_uf
