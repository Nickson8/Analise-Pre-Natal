-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_unidade_saude, inteira. Sem dado pessoal.
select co_seq_unidade_saude, nu_cnes, no_unidade_saude, tp_unidade_saude, st_ativo, no_bairro, ds_cep
  from tb_unidade_saude
 order by co_seq_unidade_saude
