-- Saúde bucal (K): fato × transacional e efeito do filtro de equipe, nas Gestações carregadas.
--   fato_odonto = tb_fat_atendimento_odonto (MIAOI: PEC e CDS) por CBO 2232/3224 (co_dim_cbo_1);
--   fato_proc   = tb_fat_proced_atend (MIP) por CBO 2232/3224;
--   trans       = tb_atend_prof por lotação 2232/3224, como na SQL 13 (sem escuta inicial, tipo 2).
-- Cidadão via tb_fat_cidadao_pec -> grupo de prontuários; data via co_dim_tempo; tipo de equipe pelo INE.
-- Mede Gestações com >= 1 atividade por origem e com cada filtro de equipe. Só agregados.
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
eq as materialized (
  select de.co_seq_dim_equipe, min(te.nu_ms) as tipo_eq
    from tb_dim_equipe de join tb_equipe e on e.nu_ine = de.nu_ine
    join tb_tipo_equipe te on te.co_seq_tipo_equipe = e.tp_equipe
   group by 1
),
fcand as materialized (
  select 'fato_odonto' as origem, f.co_fat_cidadao_pec, f.co_dim_tempo, cb.nu_cbo, f.co_dim_tipo_ficha, f.co_dim_equipe_1 as co_dim_equipe
    from tb_fat_atendimento_odonto f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
  union all
  select 'fato_proc', f.co_fat_cidadao_pec, f.co_dim_tempo, cb.nu_cbo, f.co_dim_tipo_ficha, f.co_dim_equipe
    from tb_fat_proced_atend f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
),
fpron as materialized (
  select fc.origem, pr.co_prontuario_grupo as grp, t.dt_registro::date as dt, fc.nu_cbo, fc.co_dim_tipo_ficha, eq.tipo_eq
    from fcand fc
    join tb_dim_tempo t on t.co_seq_dim_tempo = fc.co_dim_tempo
    join tb_fat_cidadao_pec c on c.co_seq_fat_cidadao_pec = fc.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = c.co_cidadao
    left join eq on eq.co_seq_dim_equipe = fc.co_dim_equipe
),
fato as materialized (
  select g.gid, f.origem, f.nu_cbo, f.co_dim_tipo_ficha, f.tipo_eq
    from fpron f join gest g on g.grp = f.grp and f.dt between g.dum and g.fim
),
ap0 as materialized (
  select co_seq_atend_prof, co_atend, co_lotacao, dt_inicio, tp_atend_prof
    from tb_atend_prof where dt_inicio >= date '2021-01-01' and tp_atend_prof <> 2
),
lot as materialized (
  select l.co_ator_papel from tb_lotacao l join tb_cbo cb on cb.co_cbo = l.co_cbo
   where left(cb.co_cbo_2002, 4) in ('2232', '3224')
),
tcand as materialized (
  select distinct pr.co_prontuario_grupo as grp, ap.dt_inicio::date as dt
    from ap0 ap join lot on lot.co_ator_papel = ap.co_lotacao
    join tb_atend a on a.co_seq_atend = ap.co_atend
    join tb_prontuario pr on pr.co_seq_prontuario = a.co_prontuario
),
trans as materialized (
  select distinct g.gid from tcand t join gest g on g.grp = t.grp and t.dt between g.dum and g.fim
),
fg as (select distinct gid from fato),
m as (
  select '01 fato: registros por origem e tipo de ficha' as medida, origem || ' / ficha ' || co_dim_tipo_ficha as valor, count(*) as n
    from fato group by 2
  union all select '02 fato: Gestações com >= 1', origem, count(distinct gid) from fato group by 2
  union all select '03 fato: Gestações com >= 1, por filtro de equipe', '1 sem filtro', count(distinct gid) from fato
  union all select '03 fato: Gestações com >= 1, por filtro de equipe', '2 eSF/eAP (70/76)', count(distinct gid) from fato where tipo_eq in ('70', '76')
  union all select '03 fato: Gestações com >= 1, por filtro de equipe', '3 eSF/eAP/eSB (70/71/76)', count(distinct gid) from fato where tipo_eq in ('70', '71', '76')
  union all select '04 fato: Gestações com >= 1, sem ASB', 'total', count(distinct gid) from fato where nu_cbo not in ('322415', '322430')
  union all select '05 fato × transacional (sem escuta inicial)', 'nos dois', count(*) from fg where gid in (select gid from trans)
  union all select '05 fato × transacional (sem escuta inicial)', 'só fato', count(*) from fg where gid not in (select gid from trans)
  union all select '05 fato × transacional (sem escuta inicial)', 'só transacional', count(*) from trans where gid not in (select gid from fg)
)
select * from m order by medida, valor;
