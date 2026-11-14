-- Gestação: desfecho (por regra) e distribuição de risco, planejamento e tipoGravidez no universo carregado.
-- Mesma base de 08-gestacao-universo.sql (identidade, exclusões, fusão, fim); desfecho conforme docs/profiling/gestacao.md:
--   1. Desfecho com IG >= 22 semanas -> Parto; 2. código de aborto (item 24-g) no grupo de prontuários, da DUM ao fim + 30 dias -> Aborto;
--   3. Desfecho com IG < 22 semanas -> Aborto; 4. sem Desfecho e DUM + 294 > Data de corte -> Em curso; 5. demais -> Não informado.
-- Parâmetros: inicio (2022-01-01), data_corte (2026-05-12). Só agregados.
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
consulta as (  -- consultas de pré-natal por Gestação (antes da fusão)
  select co_unico_pre_natal as u, count(*) as consultas from tb_atend_prof_pre_natal group by 1
),
gf as (  -- Gestação final (antes do corte): raiz do componente, Desfecho da raiz ou o mais antigo dos fundidos
  select r.u, r.grp, r.dum, r.st_alto_risco, r.st_gravidez_planejada, r.tp_gravidez,
         coalesce(r.des, (select min(x.des) from f x where x.raiz = r.u)) as des,
         coalesce((select sum(n.consultas) from consulta n
                    where n.u = r.u or n.u in (select x.u from f x where x.raiz = r.u)), 0) as consultas
    from f r
   where (r.raiz is null or (r.raiz = r.u and r.so_fusao))
),
aborto as (  -- problemas/condições com código de aborto da Nota C3 (item 24-g), por grupo de prontuários
  select x.co_prontuario_grupo as grp, coalesce(e.dt_inicio_problema, a.dt_inicio::date) as dt
    from tb_problema pr
    join tb_prontuario x on x.co_seq_prontuario = pr.co_prontuario
    join tb_problema_evolucao e on e.co_unico_problema = pr.co_unico_problema
    left join tb_atend_prof ap on ap.co_seq_atend_prof = e.co_atend_prof
    left join tb_atend a on a.co_seq_atend = ap.co_atend
    left join tb_ciap c on c.co_seq_ciap = pr.co_ciap
    left join tb_cid10 d on d.co_cid10 = pr.co_cid10
   where c.co_ciap in ('W82', 'W83') or d.nu_cid10 ~ '^(O0[2-6]|Z303)'
),
h as (
  select gf.*, least(coalesce(des, dum + 294), dum + 294) as fim, des - dum as ig_dias,
         exists (select 1 from aborto ab
                  where ab.grp = gf.grp
                    and ab.dt between gf.dum and least(coalesce(gf.des, gf.dum + 294), gf.dum + 294) + 30) as codigo_aborto
    from gf
),
final as (
  select h.*,
         case when des is not null and ig_dias >= 154 then 'Parto'
              when codigo_aborto then 'Aborto'
              when des is not null then 'Aborto'
              when dum + 294 > %(data_corte)s::date then 'Em curso'
              else 'Não informado' end as desfecho,
         case when des is not null and ig_dias >= 154 and codigo_aborto then 'Parto, apesar de código de aborto'
              when des is not null and ig_dias >= 154 and ig_dias > 294 then 'Parto, Desfecho depois de 42 semanas (fim limitado a DUM + 294)'
              when des is not null and ig_dias >= 154 then 'Parto, Desfecho entre 22 e 42 semanas'
              when codigo_aborto then 'Aborto, com código de aborto'
              when des is not null then 'Aborto, Desfecho antes de 22 semanas sem código'
              when dum + 294 > %(data_corte)s::date then 'Em curso, sem Desfecho e DUM + 294 depois da Data de corte'
              else 'Não informado, sem Desfecho e DUM + 294 já vencida' end as regra
    from h
   where least(coalesce(des, dum + 294), dum + 294) >= %(inicio)s::date
), linhas as (
  select '1 desfecho' as atributo, regra as valor, count(*) as gestacoes, round(avg(consultas), 1) as media_consultas from final group by regra
  union all
  select '2 risco', case st_alto_risco when 1 then 'Alto risco' when 0 then 'Risco habitual' else 'Não informado' end,
         count(*), round(avg(consultas), 1) from final group by 2
  union all
  select '3 planejamento', case st_gravidez_planejada when 1 then 'Sim' when 0 then 'Não' else 'Não informado' end,
         count(*), round(avg(consultas), 1) from final group by 2
  union all
  select '4 tipoGravidez', case tp_gravidez when 1 then 'Única' when 2 then 'Gemelar' when 3 then 'Tripla ou mais' else 'Não informado' end,
         count(*), round(avg(consultas), 1) from final group by 2
)
select atributo, valor, gestacoes,
       round(100.0 * gestacoes / sum(gestacoes) over (partition by atributo), 1) as pct,
       media_consultas
  from linhas
 order by atributo, gestacoes desc;
