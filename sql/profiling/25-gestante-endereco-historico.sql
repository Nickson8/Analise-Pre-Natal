-- Gestante: por que o bairro da revisão tl_cidadao vigente na Data de referência difere do bairro atual.
-- Separa revisão com bairro nulo, mudança real (ambos preenchidos), e cobertura temporal de tl_cidadao.
-- Parâmetros: inicio (2022-01-01). Só agregados.
with recursive
cp as (
  select p.co_seq_pre_natal, p.co_unico_pre_natal as u,
         p.dt_ultima_menstruacao::date as dum, p.dt_desfecho::date as des,
         p.st_alto_risco, p.st_gravidez_planejada, p.tp_gravidez,
         pr.co_prontuario_grupo as grp, ci.co_seq_cidadao as cid,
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
gest as materialized (  -- Gestação carregada: id, grupo de prontuários, cidadão ativo, Data de referência
  select fi.u as gid, f.grp, f.cid, fi.dum, least(coalesce(fi.des, fi.dum + 294), fi.dum + 294) as ref
    from final fi join f on f.u = fi.u
   cross join generate_series(1, (select 1)) as estimativa  -- só infla a estimativa do planejador
),
atual as (
  select g.gid, upper(nullif(trim(c.no_bairro), '')) as bairro, nullif(regexp_replace(c.ds_cep, '\D', '', 'g'), '') as cep
    from gest g join tb_cidadao c on c.co_seq_cidadao = g.cid
),
rev as materialized (
  select g.gid, r.dt_revisao::date as dt, r.dt_revisao::date <= g.ref as antes,
         upper(nullif(trim(t.no_bairro), '')) as bairro, nullif(regexp_replace(t.ds_cep, '\D', '', 'g'), '') as cep
    from gest g
    join tl_cidadao t on t.co_seq_cidadao = g.cid
    join tb_revisao r on r.co_seq_revisao = t.co_revisao
),
ult as (select distinct on (gid) * from rev where antes order by gid, dt desc),
m as (
  select a.gid, a.bairro, a.cep, u.gid is not null as tem, u.bairro as b_rev, u.cep as c_rev
    from atual a left join ult u using (gid)
),
r as (
  select '01 Com revisão até a Data de referência' as medida, count(*) filter (where tem) as n from m
  union all select '02 ... bairro da revisão nulo, atual preenchido', count(*) filter (where tem and b_rev is null and bairro is not null) from m
  union all select '03 ... bairro da revisão preenchido, atual nulo', count(*) filter (where tem and b_rev is not null and bairro is null) from m
  union all select '04 ... ambos preenchidos e iguais', count(*) filter (where tem and b_rev = bairro) from m
  union all select '05 ... ambos preenchidos e diferentes (mudança)', count(*) filter (where tem and b_rev <> bairro) from m
  union all select '06 ... ambos nulos', count(*) filter (where tem and b_rev is null and bairro is null) from m
  union all select '07 ... CEP ambos preenchidos e diferentes', count(*) filter (where tem and c_rev <> cep) from m
  union all select '08 Revisões de tl_cidadao das Gestantes (total)', (select count(*) from rev)
  union all select '09 ... com bairro nulo', (select count(*) from rev where bairro is null)
  union all select '10 Primeira revisão (AAAAMM)', (select to_char(min(dt), 'YYYYMM')::int from rev)
  union all select '11 Última revisão (AAAAMM)', (select to_char(max(dt), 'YYYYMM')::int from rev)
)
select medida, n from r order by medida;
