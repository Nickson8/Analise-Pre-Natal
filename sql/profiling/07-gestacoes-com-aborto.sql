-- Gestações com aborto: quantas Gestações (tb_pre_natal) têm, no mesmo prontuário, um problema/condição
-- com código de aborto da Nota C3 (item 24-g: CIAP-2 W82, W83; CID-10 O02–O06, Z30.3) registrado entre a
-- DUM e o Desfecho + 30 dias (sem Desfecho: DUM + 294 + 30), por faixa de idade gestacional no Desfecho.
-- Sem DUM, a IG é nula e a Gestação vai para a faixa própria "sem DUM" (antes caía por engano em ">= 37 sem").
-- Medição sobre todas as linhas de tb_pre_natal, antes das regras de docs/profiling/gestacao.md. Só agregados.
with aborto as (
  select pr.co_prontuario, coalesce(e.dt_inicio_problema, a.dt_inicio::date) as dt
    from tb_problema pr
    join tb_problema_evolucao e on e.co_unico_problema = pr.co_unico_problema
    left join tb_atend_prof ap on ap.co_seq_atend_prof = e.co_atend_prof
    left join tb_atend a on a.co_seq_atend = ap.co_atend
    left join tb_ciap c on c.co_seq_ciap = pr.co_ciap
    left join tb_cid10 d on d.co_cid10 = pr.co_cid10
   where c.co_ciap in ('W82', 'W83')
      or d.nu_cid10 ~ '^(O0[2-6]|Z303)'
),
g as (
  select (p.dt_desfecho::date - p.dt_ultima_menstruacao::date) / 7 as ig,
         p.dt_desfecho is not null as encerrada,
         p.dt_ultima_menstruacao is null as ig_sem_dum,
         exists (select 1 from aborto ab
                  where ab.co_prontuario = p.co_prontuario
                    and ab.dt between p.dt_ultima_menstruacao::date
                                  and coalesce(p.dt_desfecho::date, p.dt_ultima_menstruacao::date + 294) + 30) as tem_aborto
    from tb_pre_natal p
),
faixa as (
  select case when ig_sem_dum then '6 sem DUM'
              when not encerrada then '5 em curso'
              when ig < 0 or ig > 45 then '4 IG implausível'
              when ig < 22 then '1 < 22 sem'
              when ig < 37 then '2 22-36 sem'
              else '3 >= 37 sem' end as ig_no_desfecho,
         tem_aborto
    from g
)
select coalesce(ig_no_desfecho, '9 total') as ig_no_desfecho,
       count(*) as gestacoes,
       count(*) filter (where tem_aborto) as com_aborto,
       round(100.0 * count(*) filter (where tem_aborto) / count(*), 2) as pct_aborto
  from faixa
 group by rollup (ig_no_desfecho)
 order by 1;
