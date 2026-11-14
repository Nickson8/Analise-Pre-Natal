-- Volume diário de atendimentos nas semanas finais do backup, para localizar a Data de corte
-- e ver se o esquema estrela (tb_fat_*) acompanha o transacional até o último dia.
-- Só agregados. Parâmetros: inicio, fim (datas).
with dias as (
  select generate_series(%(inicio)s::date, %(fim)s::date, interval '1 day')::date as dia
),
transacional as (
  select dt_inicio::date as dia, count(*) as n
    from tb_atend_prof
   where dt_inicio >= %(inicio)s::date and dt_inicio < %(fim)s::date + 1
   group by 1
),
fai as (
  select to_date(co_dim_tempo::text, 'YYYYMMDD') as dia, count(*) as n
    from tb_fat_atendimento_individual
   where co_dim_tempo between to_char(%(inicio)s::date, 'YYYYMMDD')::bigint
                          and to_char(%(fim)s::date, 'YYYYMMDD')::bigint
   group by 1
),
proced as (
  select to_date(co_dim_tempo::text, 'YYYYMMDD') as dia, count(*) as n
    from tb_fat_proced_atend
   where co_dim_tempo between to_char(%(inicio)s::date, 'YYYYMMDD')::bigint
                          and to_char(%(fim)s::date, 'YYYYMMDD')::bigint
   group by 1
)
select d.dia, extract(isodow from d.dia)::int as dia_semana,
       coalesce(t.n, 0) as tb_atend_prof,
       coalesce(f.n, 0) as tb_fat_atendimento_individual,
       coalesce(p.n, 0) as tb_fat_proced_atend
  from dias d
  left join transacional t using (dia)
  left join fai f using (dia)
  left join proced p using (dia)
 order by d.dia;
