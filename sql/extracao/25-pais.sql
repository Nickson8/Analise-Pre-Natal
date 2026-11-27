-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_pais, inteira. Sem dado pessoal. Hierarquia cidade ≤ estado ≤ país (ADR 0011).
select co_pais, no_pais_portugues
  from tb_pais
 order by co_pais
