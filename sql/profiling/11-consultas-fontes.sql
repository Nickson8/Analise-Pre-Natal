-- Consultas de pré-natal (A/B): compara duas fontes transacionais nas Gestações carregadas (a partir do início do período).
--   PN   = atendimento com ficha de pré-natal (tb_atend_prof_pre_natal), ligado pela FK co_unico_pre_natal;
--   Nota = atendimento com CIAP-2/CID-10/ABP de gestação (item 24-f) na avaliação (rl_evolucao_avaliacao_ciap_cid),
--          no grupo de prontuários da Gestante, entre a DUM e a Data de referência.
-- Classifica cada atendimento pela fonte, CBO (A/B ou outro), janela e tipo de atendimento. Só agregados.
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
ap as (
  select ap.co_seq_atend_prof as id, ap.dt_inicio::date as dt, ap.tp_atend_prof, ap.tp_atend, ap.st_cancelado,
         left(c.co_cbo_2002, 4) as cbo4, pr.co_prontuario_grupo as grp
    from tb_atend_prof ap
    join tb_atend a on a.co_seq_atend = ap.co_atend
    join tb_prontuario pr on pr.co_seq_prontuario = a.co_prontuario
    left join tb_lotacao l on l.co_ator_papel = ap.co_lotacao
    left join tb_cbo c on c.co_cbo = l.co_cbo
   where ap.dt_inicio >= date '2021-01-01'
),
cod as (
  select distinct r.co_atend_prof as id
    from rl_evolucao_avaliacao_ciap_cid r
    left join tb_ciap c on c.co_seq_ciap = r.co_ciap
    left join tb_cid10 d on d.co_cid10 = r.co_cid10
   where c.co_ciap in ('W03', 'W78', 'W79', 'W81', 'W84', 'W85', 'ABP001')
      or d.nu_cid10 ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)'
),
pn as (
  select ap.*, m.gid, ap.dt between g.dum and g.fim as na_janela
    from tb_atend_prof_pre_natal x
    join membro m on m.u = x.co_unico_pre_natal
    join gest g on g.gid = m.gid
    join ap on ap.id = x.co_atend_prof_pre_natal
),
nota as (
  select ap.*, g.gid
    from ap join cod on cod.id = ap.id
    join gest g on g.grp = ap.grp and ap.dt between g.dum and g.fim
),
u as (
  select coalesce(p.id, n.id) as id, coalesce(p.tp_atend_prof, n.tp_atend_prof) as tp_atend_prof,
         coalesce(p.cbo4, n.cbo4) in ('2231', '2251', '2252', '2253', '2235') as cbo_ab,
         case when p.id is not null and n.id is not null then '1 PN e Nota'
              when p.id is not null and p.na_janela then '2 só PN (na janela, sem código de gestação)'
              when p.id is not null then '3 só PN (fora da janela)'
              else '4 só Nota (sem ficha de pré-natal)' end as fonte
    from pn p full join nota n on n.id = p.id and n.gid = p.gid
)
select fonte, tp_atend_prof, cbo_ab, count(*) as atendimentos
  from u group by 1, 2, 3 order by 1, 2, 3;
