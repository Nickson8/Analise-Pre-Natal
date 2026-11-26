-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Tabela de referência tb_equipe, inteira. Sem dado pessoal.
select co_seq_equipe, nu_ine, tp_equipe, st_ativo, co_unidade_saude
  from tb_equipe
 order by co_seq_equipe
