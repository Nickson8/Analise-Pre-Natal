-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_dim_procedimento, inteira. Sem dado pessoal.
select co_seq_dim_procedimento, co_proced, ds_proced, co_seq_dim_proced_ref_ab
  from tb_dim_procedimento
 order by co_seq_dim_procedimento
