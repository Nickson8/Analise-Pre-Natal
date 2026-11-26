-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_dim_tempo, inteira (desde 2021-01-01). Sem dado pessoal.
select co_seq_dim_tempo, dt_registro
  from tb_dim_tempo
 where co_seq_dim_tempo >= 20210101
 order by co_seq_dim_tempo
