-- Gestante: endereço (bairro, CEP, município) nas Gestações carregadas (docs/profiling/gestante.md).
-- Compara três fontes para o endereço vigente na Data de referência:
--   * tb_cidadao do cidadão ativo (só o estado atual, na Data de corte);
--   * tl_cidadao: última revisão do cidadão até a Data de referência (data em tb_revisao);
--   * tb_fat_cad_domiciliar: ficha de cadastro domiciliar mais recente até a Data de referência,
--     ligada pela tb_fat_familia_territorio.
-- São Carlos = tb_localidade.co_localidade 10057. Parâmetros: inicio (2022-01-01). Só agregados.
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
  select g.gid, nullif(trim(c.no_bairro), '') as bairro, nullif(regexp_replace(c.ds_cep, '\D', '', 'g'), '') as cep,
         c.co_localidade_endereco as loc
    from gest g join tb_cidadao c on c.co_seq_cidadao = g.cid
),
tl as materialized (
  select distinct on (g.gid) g.gid, nullif(trim(t.no_bairro), '') as bairro,
         nullif(regexp_replace(t.ds_cep, '\D', '', 'g'), '') as cep, t.co_localidade_endereco as loc
    from gest g
    join tl_cidadao t on t.co_seq_cidadao = g.cid
    join tb_revisao r on r.co_seq_revisao = t.co_revisao
   where r.dt_revisao::date <= g.ref
   order by g.gid, r.dt_revisao desc
),
tl_depois as materialized (  -- revisões depois da Data de referência que mudaram o bairro
  select g.gid, count(distinct upper(trim(t.no_bairro))) as bairros
    from gest g
    join tl_cidadao t on t.co_seq_cidadao = g.cid
    join tb_revisao r on r.co_seq_revisao = t.co_revisao
   where r.dt_revisao::date > g.ref
   group by g.gid
),
dom as materialized (
  select distinct on (g.gid) g.gid, nullif(trim(d.no_bairro), '') as bairro,
         nullif(regexp_replace(d.nu_cep, '\D', '', 'g'), '') as cep
    from gest g
    join tb_fat_cidadao_pec fc on fc.co_cidadao = g.cid
    join tb_fat_familia_territorio ft on ft.co_fat_cidadao_pec = fc.co_seq_fat_cidadao_pec
    join tb_fat_cad_domiciliar d on d.co_seq_fat_cad_domiciliar = ft.co_fat_cad_domiciliar
   where d.co_dim_tempo <= to_char(g.ref, 'YYYYMMDD')::int
   order by g.gid, d.co_dim_tempo desc
),
m as (
  select a.*, tl.gid is not null as tem_tl, tl.bairro as bairro_tl, tl.cep as cep_tl,
         dom.gid is not null as tem_dom, dom.bairro as bairro_dom, dom.cep as cep_dom,
         coalesce(td.bairros, 0) as bairros_depois
    from atual a left join tl using (gid) left join dom using (gid) left join tl_depois td using (gid)
),
r as (
  select '01 Gestações' as medida, count(*) as n from m
  union all select '02 Atual: bairro nulo/vazio', count(*) filter (where bairro is null) from m
  union all select '03 Atual: CEP nulo/vazio', count(*) filter (where cep is null) from m
  union all select '04 Atual: CEP sem 8 dígitos', count(*) filter (where cep !~ '^\d{8}$') from m
  union all select '05 Atual: CEP fora de 13560-000..13579-999 (faixa de São Carlos)', count(*) filter (where cep ~ '^\d{8}$' and cep not between '13560000' and '13579999') from m
  union all select '06 Atual: município = São Carlos', count(*) filter (where loc = 10057) from m
  union all select '07 Atual: município nulo', count(*) filter (where loc is null) from m
  union all select '08 Atual: outro município', count(*) filter (where loc <> 10057) from m
  union all select '09 Com revisão tl_cidadao até a Data de referência', count(*) filter (where tem_tl) from m
  union all select '10 ... bairro da revisão difere do atual (normalizado)', count(*) filter (where tem_tl and upper(bairro_tl) is distinct from upper(bairro)) from m
  union all select '12 Revisões depois da Data de referência com 2+ bairros', count(*) filter (where bairros_depois >= 2) from m
  union all select '13 Com ficha domiciliar até a Data de referência', count(*) filter (where tem_dom) from m
  union all select '14 ... bairro da ficha informado', count(*) filter (where bairro_dom is not null) from m
  union all select '15 ... bairro da ficha difere do atual (normalizado, ambos informados)', count(*) filter (where bairro_dom is not null and bairro is not null and upper(bairro_dom) <> upper(bairro)) from m
  union all select '16 ... atual nulo e ficha informada', count(*) filter (where bairro is null and bairro_dom is not null) from m
)
select medida, n, round(100.0 * n / (select count(*) from m), 1) as pct from r order by medida;
