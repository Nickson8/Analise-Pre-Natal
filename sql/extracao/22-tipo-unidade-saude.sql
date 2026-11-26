-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_tipo_unidade_saude, inteira. Sem dado pessoal.
select co_seq_tipo_unidade_saude, no_tipo_unidade_saude, co_tipo_unidade_cnes
  from tb_tipo_unidade_saude
 order by co_seq_tipo_unidade_saude
