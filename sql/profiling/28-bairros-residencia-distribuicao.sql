-- Bairros: distribuição das grafias normalizadas da Residência da Gestação (última linha de ta_cidadao até a
-- Data de referência; sem linha, tb_cidadao), só residências de São Carlos (município 10057 ou nulo) com bairro.
-- Traz a faixa de CEP dos distritos/área rural e o nome do DNE (tb_bairro) quando a grafia casa com ele.
-- Insumo do de-para data/referencia/bairros.csv. Parâmetros: inicio (2022-01-01). Só agregados.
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
aud as materialized (
  select distinct on (g.gid) g.gid, t.no_bairro, t.ds_cep, t.co_localidade_endereco as loc
    from gest g
    join ta_cidadao t on t.co_seq_cidadao = g.cid
   where t.dt_auditoria::date <= g.ref and t.co_tipo_auditoria in ('I', 'U')
   order by g.gid, t.dt_auditoria desc, t.co_seq_tacidadao desc
),
res as (
  select g.gid,
         coalesce(case when a.gid is not null then a.no_bairro else c.no_bairro end, '') as bruto,
         left(regexp_replace(coalesce(case when a.gid is not null then a.ds_cep else c.ds_cep end, ''), '\D', '', 'g'), 5) as cep5,
         case when a.gid is not null then a.loc else c.co_localidade_endereco end as loc
    from gest g
    join tb_cidadao c on c.co_seq_cidadao = g.cid
    left join aud a on a.gid = g.gid
),
bn as (
  select trim(regexp_replace(translate(upper(trim(bruto)), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'AAAAAEEEEIIIIOOOOOUUUUC'), '[^A-Z0-9]+', ' ', 'g')) as norm,
         case when cep5 in ('13577', '13578', '13579') then cep5 else 'outro' end as faixa_cep
    from res
   where coalesce(loc, 10057) = 10057
),
dne as (
  select trim(regexp_replace(translate(upper(trim(no_bairro)), 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ', 'AAAAAEEEEIIIIOOOOOUUUUC'), '[^A-Z0-9]+', ' ', 'g')) as norm,
         min(trim(no_bairro)) as grafia_dne
    from tb_bairro where co_localidade = 10057 group by 1
)
select bn.norm as grafia, bn.faixa_cep, count(*) as gestacoes, dne.grafia_dne
  from bn left join dne on dne.norm = bn.norm
 where bn.norm <> ''
 group by bn.norm, bn.faixa_cep, dne.grafia_dne
 order by gestacoes desc, grafia, bn.faixa_cep;
