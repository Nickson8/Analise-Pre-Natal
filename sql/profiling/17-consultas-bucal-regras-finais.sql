-- Consultas de pré-natal (A/B) e saúde bucal (K) com as regras decididas (docs/profiling/consultas-bucal.md),
-- sobre os fatos, nas Gestações carregadas. Funil cumulativo: cada etapa aplica a regra sobre a anterior.
--   A/B: tb_fat_atendimento_individual com CIAP/CID/ABP de gestação (tb_fat_atd_ind_problemas), CBO A/B,
--        presencial (participação 1 = não informado ou 3 = presencial), equipe eSF/eAP (70/76) pelo INE,
--        Gestante (grupo de prontuários) + janela; conta dias distintos. A = 1º dia até DUM + 90; B = >= 7 dias.
--   K:   tb_fat_atendimento_odonto (sem escuta inicial, tipo de atendimento 5; presencial) e tb_fat_proced_atend
--        (MIP), por CBO 2232/3224, equipe eSF/eAP/eSB (70/71/76), Gestante + janela.
-- Mede também nulos de unidade e equipe nos registros que passam. Só agregados.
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
fcod as materialized (
  select distinct p.co_fat_atd_ind
    from tb_fat_atd_ind_problemas p
    left join tb_dim_ciap c on c.co_seq_dim_ciap = p.co_dim_ciap
    left join tb_dim_cid d on d.co_seq_dim_cid = p.co_dim_cid
   where p.co_dim_tempo >= 20210101
     and (c.nu_ciap in ('W03', 'W78', 'W79', 'W81', 'W84', 'W85', 'ABP001')
      or d.nu_cid ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)')
),
cand as materialized (  -- registros candidatos de A/B e K, ainda sem a Gestação
  select 'AB' as pratica, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_tp_particip_cidadao as particip,
         f.co_dim_equipe_1 as co_dim_equipe, f.co_dim_unidade_saude_1 as co_dim_unidade, false as escuta
    from tb_fat_atendimento_individual f
    join fcod on fcod.co_fat_atd_ind = f.co_seq_fat_atd_ind
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235')
  union all
  select 'K', f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_tp_particip_cidadao, f.co_dim_equipe_1,
         f.co_dim_unidade_saude_1, f.co_dim_tipo_atendimento = 5
    from tb_fat_atendimento_odonto f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
  union all
  select 'K', f.co_fat_cidadao_pec, f.co_dim_tempo, null, f.co_dim_equipe, f.co_dim_unidade_saude, false
    from tb_fat_proced_atend f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
),
cpron as materialized (
  select c.pratica, pr.co_prontuario_grupo as grp, t.dt_registro::date as dt, c.particip, c.escuta,
         eq.tipo_eq, c.co_dim_equipe, c.co_dim_unidade
    from cand c
    join tb_dim_tempo t on t.co_seq_dim_tempo = c.co_dim_tempo
    join tb_fat_cidadao_pec fc on fc.co_seq_fat_cidadao_pec = c.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = fc.co_cidadao
    left join eq on eq.co_seq_dim_equipe = c.co_dim_equipe
),
r as materialized (
  select g.gid, g.dum, c.*,
         coalesce(c.particip, 1) in (1, 3) as presencial,
         case when c.pratica = 'AB' then c.tipo_eq in ('70', '76') else c.tipo_eq in ('70', '71', '76') end as equipe_ok
    from cpron c join gest g on g.grp = c.grp and c.dt between g.dum and g.fim
),
etapa as (
  select 1 as ordem, 'na janela' as regra, * from r
  union all select 2, '+ sem escuta inicial', * from r where not escuta
  union all select 3, '+ presencial (participação 1 ou 3)', * from r where not escuta and presencial
  union all select 4, '+ equipe (A/B: 70/76; K: 70/71/76)', * from r where not escuta and presencial and equipe_ok
),
por_g as (
  select ordem, regra, pratica, gid, count(*) as registros, count(distinct dt) as dias, min(dt) - min(dum) as dias_ate_1a
    from etapa group by 1, 2, 3, 4
),
aceito as (select * from r where not escuta and presencial and equipe_ok),
m as (
  select pratica || ' ' || ordem || ' ' || regra as medida, 'registros' as valor, sum(registros) as n from por_g group by 1
  union all select pratica || ' ' || ordem || ' ' || regra, 'dias-Gestação', sum(dias) from por_g group by 1
  union all select pratica || ' ' || ordem || ' ' || regra, 'Gestações com >= 1', count(*) from por_g group by 1
  union all select pratica || ' ' || ordem || ' ' || regra, 'A: Gestações com 1º dia até DUM + 90', count(*) filter (where dias_ate_1a <= 90)
    from por_g where pratica = 'AB' group by 1
  union all select pratica || ' ' || ordem || ' ' || regra, 'B: Gestações com >= 7 dias', count(*) filter (where dias >= 7)
    from por_g where pratica = 'AB' group by 1
  union all select pratica || ' 9 final: nulos', 'unidade nula', count(*) filter (where co_dim_unidade is null) from aceito group by pratica
  union all select pratica || ' 9 final: nulos', 'sem equipe (antes do filtro)', count(*) filter (where co_dim_equipe is null)
    from r where not escuta and presencial group by pratica
  union all select pratica || ' 9 final: participação', coalesce(particip::text, 'MIP (sem campo)'), count(*) from aceito group by pratica, particip
)
select * from m order by medida, valor;
