-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_tipo_equipe, inteira. Sem dado pessoal.
select co_seq_tipo_equipe, nu_ms, sg_tipo_equipe, no_tipo_equipe
  from tb_tipo_equipe
 order by co_seq_tipo_equipe
