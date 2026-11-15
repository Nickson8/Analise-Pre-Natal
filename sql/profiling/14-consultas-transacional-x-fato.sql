-- Consultas de pré-natal (A/B): transacional × fato, nas Gestações carregadas.
--   trans = tb_atend_prof com CIAP/CID/ABP de gestação na avaliação, CBO A/B, no grupo de prontuários, na janela;
--   fato  = tb_fat_atendimento_individual com o mesmo critério em tb_fat_atd_ind_problemas, CBO A/B (co_dim_cbo_1),
--           cidadão via tb_fat_cidadao_pec, data via co_dim_tempo.
-- Compara, por Gestação, o número de dias com consulta em cada fonte, e mostra o tipo de ficha do fato. Só agregados.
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
membro as materialized (  -- co_unico_pre_natal -> Gestação carregada (fusão: todo o componente vai para a raiz)
  select f.u, coalesce(case when f.so_fusao then f.raiz end, f.u) as gid
    from f cross join generate_series(1, (select 1)) as estimativa  -- idem
   where coalesce(case when f.so_fusao then f.raiz end, f.u) in (select gid from gest)
),
cod as materialized (
  select distinct r.co_atend_prof as id
    from rl_evolucao_avaliacao_ciap_cid r
    left join tb_ciap c on c.co_seq_ciap = r.co_ciap
    left join tb_cid10 d on d.co_cid10 = r.co_cid10
   where c.co_ciap in ('W03', 'W78', 'W79', 'W81', 'W84', 'W85', 'ABP001')
      or d.nu_cid10 ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)'
),
ap0 as materialized (  -- atendimentos desde 2021, lidos em sequência; materializar evita milhões de buscas
                       -- aleatórias por índice em tb_atend_prof (7 GB), que estouravam o statement_timeout
  select co_seq_atend_prof, co_atend, co_lotacao, dt_inicio, tp_atend_prof, tp_participacao_cidadao, st_cancelado
    from tb_atend_prof where dt_inicio >= date '2021-01-01'
),
tcand as materialized (
  select distinct pr.co_prontuario_grupo as grp, ap.dt_inicio::date as dt
    from ap0 ap
    join cod on cod.id = ap.co_seq_atend_prof
    join tb_atend a on a.co_seq_atend = ap.co_atend
    join tb_prontuario pr on pr.co_seq_prontuario = a.co_prontuario
    join tb_lotacao l on l.co_ator_papel = ap.co_lotacao
    join tb_cbo cb on cb.co_cbo = l.co_cbo
   where left(cb.co_cbo_2002, 4) in ('2231', '2251', '2252', '2253', '2235')
     and ap.dt_inicio >= date '2021-01-01'
),
trans as materialized (
  select distinct g.gid, t.dt from tcand t join gest g on g.grp = t.grp and t.dt between g.dum and g.fim
),
fcod as materialized (
  select distinct p.co_fat_atd_ind
    from tb_fat_atd_ind_problemas p
    left join tb_dim_ciap c on c.co_seq_dim_ciap = p.co_dim_ciap
    left join tb_dim_cid d on d.co_seq_dim_cid = p.co_dim_cid
   where p.co_dim_tempo >= 20210101
     and (c.nu_ciap in ('W03', 'W78', 'W79', 'W81', 'W84', 'W85', 'ABP001')
      or d.nu_cid ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)')
),
fcand as materialized (
  select pr.co_prontuario_grupo as grp, t.dt_registro::date as dt, f.co_dim_tipo_ficha
    from tb_fat_atendimento_individual f
    join fcod on fcod.co_fat_atd_ind = f.co_seq_fat_atd_ind
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
    join tb_dim_tempo t on t.co_seq_dim_tempo = f.co_dim_tempo
    join tb_fat_cidadao_pec fc on fc.co_seq_fat_cidadao_pec = f.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = fc.co_cidadao
   where left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235')
),
fat as materialized (
  select g.gid, fc.dt, fc.co_dim_tipo_ficha from fcand fc join gest g on g.grp = fc.grp and fc.dt between g.dum and g.fim
),
fat_dia as (select distinct gid, dt from fat),
cmpf as (
  select coalesce(t.gid, f.gid) as gid,
         case when t.gid is null then 'só fato' when f.gid is null then 'só transacional' else 'nos dois' end as onde
    from trans t full join fat_dia f on f.gid = t.gid and f.dt = t.dt
),
m as (
  select '01 fato: registros por tipo de ficha' as medida, co_dim_tipo_ficha::text as valor, count(*) as n from fat group by 2
  union all select '02 dias-Gestação com consulta', onde, count(*) from cmpf group by 2
  union all select '03 Gestações com consulta: transacional', 'total', count(distinct gid) from trans
  union all select '04 Gestações com consulta: fato', 'total', count(distinct gid) from fat
  union all select '05 Gestações com >= 7 dias de consulta: transacional', 'total', count(*) from (select gid from trans group by 1 having count(*) >= 7) x
  union all select '06 Gestações com >= 7 dias de consulta: fato', 'total', count(*) from (select gid from fat_dia group by 1 having count(*) >= 7) x
)
select * from m order by medida, valor;
