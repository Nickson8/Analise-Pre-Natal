-- Gestante: data de nascimento e escolaridade nas Gestações carregadas (docs/profiling/gestante.md).
-- Fonte principal: tb_cidadao do cidadão ativo da Gestação (ADR 0005). Compara com:
--   * os outros cidadãos do grupo de prontuários (cadastros unificados, inativos);
--   * tl_cidadao (revisões Envers, data em tb_revisao): escolaridade vigente na Data de referência;
--   * tb_fat_cad_individual (ficha de cadastro individual mais recente até a Data de referência).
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
ci as (
  select g.gid, g.ref, c.dt_nascimento as nasc, c.co_escolaridade as esc
    from gest g join tb_cidadao c on c.co_seq_cidadao = g.cid
),
grupo as (  -- todos os cidadãos do grupo de prontuários da Gestante
  select g.gid,
         bool_or(c.dt_nascimento is not null) as tem_nasc,
         bool_or(c.co_escolaridade is not null) as tem_esc,
         count(distinct c.dt_nascimento) as nascs,
         count(distinct c.co_escolaridade) as escs
    from gest g
    join tb_prontuario pr on pr.co_prontuario_grupo = g.grp
    join tb_cidadao c on c.co_seq_cidadao = pr.co_cidadao
   group by g.gid
),
tl as materialized (  -- escolaridade da última revisão do cidadão até a Data de referência
  select distinct on (g.gid) g.gid, t.co_escolaridade as esc
    from gest g
    join tl_cidadao t on t.co_seq_cidadao = g.cid
    join tb_revisao r on r.co_seq_revisao = t.co_revisao
   where r.dt_revisao::date <= g.ref
   order by g.gid, r.dt_revisao desc
),
fci as materialized (  -- ficha de cadastro individual mais recente até a Data de referência
  select distinct on (g.gid) g.gid, d.co_ordem as esc  -- co_ordem 1..15 = tb_escolaridade; 16 = Não informado
    from gest g
    join tb_fat_cidadao_pec fc on fc.co_cidadao = g.cid
    join tb_fat_cad_individual f on f.co_fat_cidadao_pec = fc.co_seq_fat_cidadao_pec
    join tb_dim_tipo_escolaridade d on d.co_seq_dim_tipo_escolaridade = f.co_dim_tipo_escolaridade
   where f.co_dim_tempo <= to_char(g.ref, 'YYYYMMDD')::int
   order by g.gid, f.co_dim_tempo desc
),
m as (
  select ci.*, gr.tem_nasc, gr.tem_esc, gr.nascs, gr.escs,
         extract(year from age(ci.ref, ci.nasc))::int as idade,
         tl.gid is not null as tem_tl, tl.esc as esc_tl,
         fci.gid is not null as tem_fci, nullif(fci.esc, 16) as esc_fci
    from ci join grupo gr using (gid) left join tl using (gid) left join fci using (gid)
),
r as (
  select '01 Gestações' as medida, count(*) as n from m
  union all select '02 Nascimento nulo no cidadão ativo', count(*) filter (where nasc is null) from m
  union all select '03 ... e preenchido em outro cidadão do grupo', count(*) filter (where nasc is null and tem_nasc) from m
  union all select '04 Nascimentos diferentes no grupo', count(*) filter (where nascs > 1) from m
  union all select '05 Idade na Data de referência < 10', count(*) filter (where idade < 10) from m
  union all select '06 Idade 10 a 19', count(*) filter (where idade between 10 and 19) from m
  union all select '07 Idade 20 a 34', count(*) filter (where idade between 20 and 34) from m
  union all select '08 Idade 35 a 55', count(*) filter (where idade between 35 and 55) from m
  union all select '09 Idade > 55', count(*) filter (where idade > 55) from m
  union all select '10 Escolaridade nula no cidadão ativo', count(*) filter (where esc is null) from m
  union all select '11 ... e preenchida em outro cidadão do grupo', count(*) filter (where esc is null and tem_esc) from m
  union all select '12 Escolaridades diferentes no grupo', count(*) filter (where escs > 1) from m
  union all select '13 Com revisão tl_cidadao até a Data de referência', count(*) filter (where tem_tl) from m
  union all select '14 ... escolaridade da revisão difere da atual', count(*) filter (where tem_tl and esc_tl is distinct from esc) from m
  union all select '15 ... revisão nula e atual preenchida', count(*) filter (where tem_tl and esc_tl is null and esc is not null) from m
  union all select '16 Com ficha de cadastro individual até a Data de referência', count(*) filter (where tem_fci) from m
  union all select '17 ... escolaridade da ficha informada', count(*) filter (where esc_fci is not null) from m
  union all select '18 ... ficha difere da atual (ambas informadas)', count(*) filter (where esc_fci is not null and esc is not null and esc_fci <> esc) from m
  union all select '19 ... atual nula e ficha informada', count(*) filter (where esc is null and esc_fci is not null) from m
)
select medida, n, round(100.0 * n / (select count(*) from m), 1) as pct from r order by medida;
