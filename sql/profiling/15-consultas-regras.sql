-- Consultas de pré-natal (A/B): efeito das regras candidatas nas Gestações carregadas.
-- Mesma consulta da SQL 12 (CIAP/CID/ABP de gestação, CBO A/B, grupo de prontuários, janela).
-- Variantes: contar consultas ou dias (dedup diária); filtrar ou não por equipe eSF/eAP (70/76) da lotação.
-- Mede Gestações com A (1ª consulta até 12s6d = DUM + 90 dias) e com B (>= 7), e a composição dos dias com
-- mais de uma consulta (categorias de CBO no dia). Só agregados.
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
tele as (
  select distinct rp.co_atend_prof as id
    from rl_atend_proced rp join tb_proced p on p.co_seq_proced = rp.co_proced
   where p.co_proced = '0301010250'
),
ap0 as materialized (  -- atendimentos desde 2021, lidos em sequência; materializar evita milhões de buscas
                       -- aleatórias por índice em tb_atend_prof (7 GB), que estouravam o statement_timeout
  select co_seq_atend_prof, co_atend, co_lotacao, dt_inicio, tp_atend_prof, tp_participacao_cidadao, st_cancelado
    from tb_atend_prof where dt_inicio >= date '2021-01-01'
),
cand as materialized (  -- consultas candidatas (sem a Gestação), para o planejador não aninhar loops sobre `gest`
  select pr.co_prontuario_grupo as grp, ap.co_seq_atend_prof as id, ap.dt_inicio::date as dt, ap.st_cancelado,
         ap.tp_atend_prof, ap.tp_participacao_cidadao as particip, a.tp_local_atend,
         a.co_unidade_saude as us_atend, l.co_unidade_saude as us_lot,
         tea.nu_ms as tipo_eq_atend, tel.nu_ms as tipo_eq_lot, left(cb.co_cbo_2002, 4) as cbo4,
         tele.id is not null as tele
    from ap0 ap
    join cod on cod.id = ap.co_seq_atend_prof
    join tb_atend a on a.co_seq_atend = ap.co_atend
    join tb_prontuario pr on pr.co_seq_prontuario = a.co_prontuario
    join tb_lotacao l on l.co_ator_papel = ap.co_lotacao
    join tb_cbo cb on cb.co_cbo = l.co_cbo
    left join tb_equipe ea on ea.co_seq_equipe = a.co_equipe
    left join tb_tipo_equipe tea on tea.co_seq_tipo_equipe = ea.tp_equipe
    left join tb_equipe el on el.co_seq_equipe = l.co_equipe
    left join tb_tipo_equipe tel on tel.co_seq_tipo_equipe = el.tp_equipe
    left join tele on tele.id = ap.co_seq_atend_prof
   where left(cb.co_cbo_2002, 4) in ('2231', '2251', '2252', '2253', '2235')
     and ap.dt_inicio >= date '2021-01-01'
),
c as materialized (
  select g.gid, cand.* from cand join gest g on g.grp = cand.grp and cand.dt between g.dum and g.fim
),
por_g as (
  select g.gid,
         count(c.id) as consultas,
         count(distinct c.dt) as dias,
         count(c.id) filter (where c.tipo_eq_lot in ('70', '76')) as consultas_eq,
         count(distinct c.dt) filter (where c.tipo_eq_lot in ('70', '76')) as dias_eq,
         bool_or(c.dt <= g.dum + 90) as a,
         coalesce(bool_or(c.dt <= g.dum + 90) filter (where c.tipo_eq_lot in ('70', '76')), false) as a_eq
    from gest g left join c on c.gid = g.gid
   group by g.gid
),
dia as (
  select gid, dt, count(*) as n,
         case when bool_or(cbo4 = '2235') and bool_or(cbo4 <> '2235') then 'médico + enfermeiro'
              when bool_and(cbo4 = '2235') then 'só enfermeiro' else 'só médico' end as composicao
    from c group by 1, 2 having count(*) > 1
),
m as (
  select '01 Gestações carregadas' as medida, 'total' as valor, count(*) as n from por_g
  union all select '02 A: Gestações com 1ª consulta até 12s6d', 'sem filtro de equipe', count(*) filter (where a) from por_g
  union all select '02 A: Gestações com 1ª consulta até 12s6d', 'lotação eSF/eAP', count(*) filter (where a_eq) from por_g
  union all select '03 B: Gestações com >= 7', '1 consultas, sem filtro', count(*) filter (where consultas >= 7) from por_g
  union all select '03 B: Gestações com >= 7', '2 dias, sem filtro', count(*) filter (where dias >= 7) from por_g
  union all select '03 B: Gestações com >= 7', '3 consultas, lotação eSF/eAP', count(*) filter (where consultas_eq >= 7) from por_g
  union all select '03 B: Gestações com >= 7', '4 dias, lotação eSF/eAP', count(*) filter (where dias_eq >= 7) from por_g
  union all select '04 dias com > 1 consulta: composição', composicao, count(*) from dia group by 2
)
select * from m order by medida, valor;
