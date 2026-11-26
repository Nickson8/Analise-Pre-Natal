-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_escolaridade, inteira. Sem dado pessoal.
select co_escolaridade, no_escolaridade
  from tb_escolaridade
 order by co_escolaridade
