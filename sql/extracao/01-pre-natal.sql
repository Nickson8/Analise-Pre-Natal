-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- tb_pre_natal inteira (12.680 linhas): a identidade e a fusão (ADR 0005) precisam também das Gestações anteriores a 2022.
select co_seq_pre_natal, co_unico_pre_natal, co_prontuario, tp_gravidez,
       dt_ultima_menstruacao, dt_desfecho, st_gravidez_planejada, st_alto_risco
  from tb_pre_natal
 order by co_seq_pre_natal
