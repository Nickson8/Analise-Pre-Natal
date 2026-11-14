-- Gestação: funil do universo (da linha de tb_pre_natal até a Gestação carregada), a partir do início do período.
-- Regras (docs/profiling/gestacao.md, ADR 0004 e 0005):
--   * Gestação = co_unico_pre_natal; atributos da cópia no cidadão ativo (senão a original);
--   * excluídas: sem DUM, Desfecho antes da DUM;
--   * Gestações da mesma pessoa (grupo de prontuários) com janelas sobrepostas formam um componente:
--     fundido na de menor co_unico_pre_natal se todos os pares têm DUMs a até 30 dias; senão, excluído inteiro;
--   * fim = Desfecho ou DUM + 294, o que vier primeiro (= Data de referência); período: fim >= inicio.
-- Para as Gestações excluídas, o período é dado pelo fim bruto (ou pelo Desfecho, quando não há DUM).
-- Parâmetros: inicio (2022-01-01). Só agregados.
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
etapa as (
  select '01 Linhas de tb_pre_natal (cópias incluídas)' as etapa,
         (select count(*) from cp join g on g.u = cp.u where g.no_periodo) as gestacoes, 'ponto de partida' as tratamento
  union all
  select '02 Gestações distintas (co_unico_pre_natal)', count(*), 'grão da Gestação' from g where no_periodo
  union all
  select '03 Gestações com cópias de unificação', count(*), 'uma linha por Gestação; atributos da cópia no cidadão ativo'
    from g where no_periodo and copias > 1
  union all
  select '04 Gestações com cópias divergentes', count(*), 'vale a cópia no cidadão ativo'
    from g where no_periodo and u in (select u from divergente)
  union all
  select '05 Sem DUM', count(*), 'excluída' from g where no_periodo and invalida = 'sem DUM'
  union all
  select '06 Desfecho antes da DUM', count(*), 'excluída' from g where no_periodo and invalida = 'Desfecho antes da DUM'
  union all
  select '07 Componentes de Gestações sobrepostas com DUMs a até 30 dias', count(*), 'fundidas numa Gestação'
    from cmp_tipo t join v on v.u = t.raiz where t.so_fusao and v.no_periodo
  union all
  select '08 Gestações absorvidas pela fusão', count(*), 'somem; consultas e Desfecho vão para a Gestação fundida'
    from f where so_fusao and raiz <> u and no_periodo
  union all
  select '09 Gestações sobrepostas com DUMs a mais de 30 dias', count(*), 'excluídas (o componente inteiro)'
    from f where so_fusao = false and no_periodo
  union all
  select '10 Gestações carregadas', count(*), 'universo do DW' from final
)
select * from etapa order by etapa;
