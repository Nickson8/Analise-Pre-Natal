-- Gestante: endereço vigente na Data de referência pela auditoria ta_cidadao (uma linha completa do cidadão
-- por inserção/alteração, 2021 em diante; tl_cidadao parou em jan/2021), comparado com o atual (tb_cidadao).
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
  select g.gid, upper(nullif(trim(c.no_bairro), '')) as bairro, nullif(regexp_replace(c.ds_cep, '\D', '', 'g'), '') as cep,
         c.co_localidade_endereco as loc
    from gest g join tb_cidadao c on c.co_seq_cidadao = g.cid
),
aud as materialized (
  select distinct on (g.gid) g.gid, upper(nullif(trim(t.no_bairro), '')) as bairro,
         nullif(regexp_replace(t.ds_cep, '\D', '', 'g'), '') as cep, t.co_localidade_endereco as loc
    from gest g
    join ta_cidadao t on t.co_seq_cidadao = g.cid
   where t.dt_auditoria::date <= g.ref and t.co_tipo_auditoria in ('I', 'U')
   order by g.gid, t.dt_auditoria desc, t.co_seq_tacidadao desc
),
m as (
  select a.*, u.gid is not null as tem, u.bairro as b_aud, u.cep as c_aud, u.loc as l_aud
    from atual a left join aud u using (gid)
),
r as (
  select '01 Gestações' as medida, count(*) as n from m
  union all select '02 Com linha de auditoria até a Data de referência', count(*) filter (where tem) from m
  union all select '03 ... bairro igual ao atual', count(*) filter (where tem and b_aud = bairro) from m
  union all select '04 ... bairro diferente do atual (ambos preenchidos)', count(*) filter (where tem and b_aud <> bairro) from m
  union all select '05 ... bairro nulo na auditoria, atual preenchido', count(*) filter (where tem and b_aud is null and bairro is not null) from m
  union all select '06 ... bairro preenchido na auditoria, atual nulo', count(*) filter (where tem and b_aud is not null and bairro is null) from m
  union all select '07 ... bairro nulo nas duas', count(*) filter (where tem and b_aud is null and bairro is null) from m
  union all select '08 ... CEP diferente do atual (ambos preenchidos)', count(*) filter (where tem and c_aud <> cep) from m
  union all select '09 ... município São Carlos na auditoria', count(*) filter (where tem and l_aud = 10057) from m
  union all select '10 ... outro município na auditoria', count(*) filter (where tem and l_aud <> 10057) from m
  union all select '11 ... município nulo na auditoria', count(*) filter (where tem and l_aud is null) from m
  union all select '12 Sem auditoria até a Data de referência: bairro atual nulo', count(*) filter (where not tem and bairro is null) from m
)
select medida, n, round(100.0 * n / (select count(*) from m), 1) as pct from r order by medida;
