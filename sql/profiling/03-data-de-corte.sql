-- Data de corte: data máxima e número de registros com data futura (> data de corte estimada)
-- nas tabelas transacionais e nos fatos do PEC usados pelo DW de pré-natal.
-- Datas dos fatos vêm de co_dim_tempo (AAAAMMDD; 30001231 = sem data).
-- Só agregados. Parâmetro: limite (data acima da qual a data é tratada como futura/implausível).
select 'tb_atend.dt_inicio' as origem, max(dt_inicio)::date as max_data,
       count(*) filter (where dt_inicio::date > %(limite)s::date) as n_apos_limite, count(*) as n
  from tb_atend
union all
select 'tb_atend_prof.dt_inicio', max(dt_inicio)::date,
       count(*) filter (where dt_inicio::date > %(limite)s::date), count(*)
  from tb_atend_prof
union all
select 'tb_exame_requisitado.dt_solicitacao', max(dt_solicitacao)::date,
       count(*) filter (where dt_solicitacao::date > %(limite)s::date), count(*)
  from tb_exame_requisitado
union all
select 'tb_revisao.dt_revisao', max(dt_revisao)::date,
       count(*) filter (where dt_revisao::date > %(limite)s::date), count(*)
  from tb_revisao
union all
select 'tb_pre_natal.dt_ultima_menstruacao', max(dt_ultima_menstruacao)::date,
       count(*) filter (where dt_ultima_menstruacao::date > %(limite)s::date), count(*)
  from tb_pre_natal
union all
select 'tb_pre_natal.dt_desfecho', max(dt_desfecho)::date,
       count(*) filter (where dt_desfecho::date > %(limite)s::date), count(*)
  from tb_pre_natal
union all
select 'tb_fat_atendimento_individual.co_dim_tempo', max(to_date(co_dim_tempo::text,'YYYYMMDD')) filter (where co_dim_tempo < 30000000),
       count(*) filter (where co_dim_tempo < 30000000 and to_date(co_dim_tempo::text,'YYYYMMDD') > %(limite)s::date), count(*)
  from tb_fat_atendimento_individual
union all
select 'tb_fat_atendimento_odonto.co_dim_tempo', max(to_date(co_dim_tempo::text,'YYYYMMDD')) filter (where co_dim_tempo < 30000000),
       count(*) filter (where co_dim_tempo < 30000000 and to_date(co_dim_tempo::text,'YYYYMMDD') > %(limite)s::date), count(*)
  from tb_fat_atendimento_odonto
union all
select 'tb_fat_proced_atend.co_dim_tempo', max(to_date(co_dim_tempo::text,'YYYYMMDD')) filter (where co_dim_tempo < 30000000),
       count(*) filter (where co_dim_tempo < 30000000 and to_date(co_dim_tempo::text,'YYYYMMDD') > %(limite)s::date), count(*)
  from tb_fat_proced_atend
union all
select 'tb_fat_atd_ind_procedimentos.co_dim_tempo', max(to_date(co_dim_tempo::text,'YYYYMMDD')) filter (where co_dim_tempo < 30000000),
       count(*) filter (where co_dim_tempo < 30000000 and to_date(co_dim_tempo::text,'YYYYMMDD') > %(limite)s::date), count(*)
  from tb_fat_atd_ind_procedimentos
order by 1;
