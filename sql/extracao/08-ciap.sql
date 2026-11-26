-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_ciap, inteira. Sem dado pessoal.
select co_seq_ciap, co_ciap, ds_ciap
  from tb_ciap
 order by co_seq_ciap
