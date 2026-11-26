-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_tipo_gravidez, inteira. Sem dado pessoal.
select co_tipo_gravidez, no_tipo_gravidez
  from tb_tipo_gravidez
 order by co_tipo_gravidez
