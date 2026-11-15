-- Qual data define o trimestre de um exame avaliado: a do registro da avaliação ou a da realização (coleta)?
-- Fonte: transacional tb_exame_requisitado (avaliado = co_atend_prof_resultado preenchido), lista da Nota
-- (sem anti-HTLV, ABEX018/019 convertidos). Os testes rápidos (fato, cenário 1 do sql/profiling/18) entram
-- iguais nas duas versões, com a data do registro. Sem filtro de CBO nem de participação neste comparativo.
-- Mede o atraso realização → avaliação e G/H com cada data. Só agregados.
with recursive
cp as (
  select p.co_seq_pre_natal, p.co_unico_pre_natal as u,
         p.dt_ultima_menstruacao::date as dum, p.dt_desfecho::date as des,
         p.st_alto_risco, p.st_gravidez_planejada, p.tp_gravidez,
         pr.co_prontuario_grupo as grp,
         count(*) over (partition by p.co_unico_pre_natal) as copias,
         row_number() over (partition by p.co_unico_pre_natal
                            order by ci.st_ativo desc, (p.co_seq_pre_natal = p.co_unico_pre_natal) desc) as rn
    from tb_pre_natal p
    join tb_prontuario pr on pr.co_seq_prontuario = p.co_prontuario
    join tb_cidadao ci on ci.co_seq_cidadao = pr.co_cidadao
),
divergente as (
  select u from cp group by u
  having count(distinct coalesce(dum, date '1900-01-01')) > 1
      or count(distinct coalesce(des, date '1900-01-01')) > 1
      or count(distinct st_alto_risco) > 1
      or count(distinct coalesce(st_gravidez_planejada, -1)) > 1
      or count(distinct coalesce(tp_gravidez, -1)) > 1
),
g as (
  select cp.*,
         case when dum is null then 'sem DUM' when des < dum then 'Desfecho antes da DUM' end as invalida,
         least(coalesce(des, dum + 294), dum + 294) as fim,
         coalesce(least(coalesce(des, dum + 294), dum + 294), des) >= %(inicio)s::date as no_periodo
    from cp where rn = 1
),
v as (select * from g where invalida is null),
par as (
  select a.u as ua, b.u as ub, abs(b.dum - a.dum) <= 30 as fundir
    from v a join v b on a.grp = b.grp and a.u < b.u
   where a.dum <= b.fim and b.dum <= a.fim
),
aresta as (select ua as a, ub as b from par union select ub, ua from par),
comp (u, raiz) as (
  select a, a from aresta
  union
  select e.b, c.raiz from comp c join aresta e on e.a = c.u
),
cmp as (select u, min(raiz) as raiz from comp group by u),
cmp_tipo as (
  select c.raiz, bool_and(p.fundir) as so_fusao
    from cmp c join par p on p.ua = c.u
   group by c.raiz
),
f as (
  select v.*, c.raiz, t.so_fusao
    from v left join cmp c on c.u = v.u left join cmp_tipo t on t.raiz = c.raiz
),
gf as (  -- Gestação final (antes do corte): raiz do componente, Desfecho da raiz ou o mais antigo dos fundidos
  select r.u, r.dum,
         coalesce(r.des, (select min(x.des) from f x where x.raiz = r.u)) as des
    from f r
   where (r.raiz is null or (r.raiz = r.u and r.so_fusao))
),
final as (
  select * from gf where least(coalesce(des, dum + 294), dum + 294) >= %(inicio)s::date
),
gest as materialized (  -- Gestação carregada: id, grupo de prontuários, janela
  select fi.u as gid, f.grp, fi.dum, least(coalesce(fi.des, fi.dum + 294), fi.dum + 294) as fim
    from final fi join f on f.u = fi.u
   cross join generate_series(1, (select 1)) as estimativa  -- não muda as linhas; só faz o planejador estimar
                                                            -- ~1000 linhas (e não 1) e usar hash join
),
ex (co_proced, agravo) as (values
  ('0213010780','HIV'), ('0213010500','HIV'), ('0202030300','HIV'), ('ABEX018','HIV'),
  ('0202031098','Sífilis'), ('0202031110','Sífilis'), ('ABEX019','Sífilis'), ('0202031179','Sífilis'),
  ('0202030784','Hepatite B'), ('0202030970','Hepatite B'), ('0213010208','Hepatite B'),
  ('0202030059','Hepatite C'), ('0202030679','Hepatite C')
),
tr (co_proced, agravo) as (values
  ('0214010040','HIV'), ('0214010279','HIV'), ('0214010058','HIV'), ('ABPG024','HIV'), ('ABPG023','HIV'),
  ('0214010074','Sífilis'), ('ABPG026','Sífilis'), ('0214010082','Sífilis'), ('0214010252','Sífilis'),
  ('0214010104','Hepatite B'), ('0214010236','Hepatite B'),
  ('0214010090','Hepatite C'), ('ABPG025','Hepatite C'), ('0214010309','Hepatite C')
),
exc as materialized (  -- exames avaliados, transacional, ainda sem a Gestação
  select ex.agravo, pr.co_prontuario_grupo as grp, e.dt_realizacao::date as dt_real, ap.dt_inicio::date as dt_aval
    from tb_exame_requisitado e
    join tb_proced p on p.co_seq_proced = e.co_proced
    join ex on ex.co_proced = p.co_proced
    join tb_atend_prof ap on ap.co_seq_atend_prof = e.co_atend_prof_resultado
    join tb_prontuario pr on pr.co_seq_prontuario = e.co_prontuario
   where ap.dt_inicio >= '2021-01-01'
),
dtr as materialized (select dp.co_seq_dim_procedimento as id, tr.agravo from tb_dim_procedimento dp join tr on tr.co_proced = dp.co_proced),
trc as materialized (  -- testes rápidos do fato (FAI avaliado + MIP), CBO de G/H
  select dtr.agravo, f.co_fat_cidadao_pec, f.co_dim_tempo
    from tb_fat_atd_ind_procedimentos f join dtr on dtr.id = f.co_dim_procedimento_avaliado
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235', '2234', '3222')
  union all
  select dtr.agravo, f.co_fat_cidadao_pec, f.co_dim_tempo
    from tb_fat_proced_atend_proced f join dtr on dtr.id = f.co_dim_procedimento
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235', '2234', '3222')
),
trp as materialized (
  select t.agravo, pr.co_prontuario_grupo as grp, dt.dt_registro::date as dt
    from trc t
    join tb_dim_tempo dt on dt.co_seq_dim_tempo = t.co_dim_tempo
    join tb_fat_cidadao_pec fc on fc.co_seq_fat_cidadao_pec = t.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = fc.co_cidadao
),
reg as (  -- uma linha por (versão da data, registro): 'avaliação' e 'realização' (sem realização, usa a avaliação)
  select v.versao, x.agravo, x.grp, case when v.versao = 'realização' then coalesce(x.dt_real, x.dt_aval) else x.dt_aval end as dt
    from exc x cross join (values ('avaliação'), ('realização')) v(versao)
  union all
  select v.versao, t.agravo, t.grp, t.dt from trp t cross join (values ('avaliação'), ('realização')) v(versao)
),
r as materialized (
  select g.gid, reg.versao, reg.agravo, reg.dt - g.dum as ig
    from reg join gest g on g.grp = reg.grp and reg.dt between g.dum and g.fim
),
porg as (
  select versao, gid,
         count(distinct agravo) filter (where ig <= 97) = 4 as g,
         count(distinct agravo) filter (where ig >= 196 and agravo in ('HIV', 'Sífilis')) = 2 as h
    from r group by 1, 2
),
exg as materialized (  -- exames avaliados ligados à Gestação pela data da avaliação
  select g.gid, x.dt_real - g.dum as ig_real, x.dt_aval - g.dum as ig_aval, x.dt_aval - x.dt_real as atraso
    from exc x join gest g on g.grp = x.grp and x.dt_aval between g.dum and g.fim
),
m as (
  select '1 G/H por data' as bloco, versao || ' | G' as medida, count(*) filter (where g) as n from porg group by versao
  union all select '1 G/H por data', versao || ' | H', count(*) filter (where h) from porg group by versao
  union all select '2 exames avaliados na janela', 'total', count(*) from exg
  union all select '2 exames avaliados na janela', 'sem data de realização', count(*) filter (where ig_real is null) from exg
  union all select '2 exames avaliados na janela', 'realização no 1º tri, avaliação depois', count(*) filter (where ig_real <= 97 and ig_aval > 97) from exg
  union all select '2 exames avaliados na janela', 'realização no 2º tri, avaliação no 3º', count(*) filter (where ig_real between 98 and 195 and ig_aval >= 196) from exg
  union all select '2 exames avaliados na janela', 'realização depois da avaliação', count(*) filter (where atraso < 0) from exg
  union all select '3 atraso realização → avaliação (dias)', 'p25', percentile_disc(0.25) within group (order by atraso) from exg
  union all select '3 atraso realização → avaliação (dias)', 'p50', percentile_disc(0.5) within group (order by atraso) from exg
  union all select '3 atraso realização → avaliação (dias)', 'p75', percentile_disc(0.75) within group (order by atraso) from exg
  union all select '3 atraso realização → avaliação (dias)', 'p90', percentile_disc(0.9) within group (order by atraso) from exg
)
select * from m order by bloco, medida;
