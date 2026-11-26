-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Evoluções desses problemas desde 2021-01-01, com a data do atendimento (usada quando dt_inicio_problema é nula).
-- Sem ds_observacao (texto livre).
select e.co_seq_problema_evolucao, e.co_unico_problema, e.dt_inicio_problema, a.dt_inicio::date as dt_atendimento
  from tb_problema_evolucao e
  left join tb_atend_prof ap on ap.co_seq_atend_prof = e.co_atend_prof
  left join tb_atend a on a.co_seq_atend = ap.co_atend
 where e.co_unico_problema in (select p.co_unico_problema from tb_problema p where p.co_prontuario in (select pr.co_seq_prontuario from tb_prontuario pr where pr.co_prontuario_grupo in (select x.co_prontuario_grupo from tb_pre_natal pn join tb_prontuario x on x.co_seq_prontuario = pn.co_prontuario)))
   and coalesce(e.dt_inicio_problema, a.dt_inicio::date) >= date '2021-01-01'
 order by e.co_seq_problema_evolucao
