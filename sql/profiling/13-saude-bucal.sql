-- Saúde bucal (K) nas Gestações carregadas: atividades por CBO 2232 (cirurgião-dentista) e família 3224 (TSB/ASB),
-- entre a DUM e a Data de referência, por origem:
--   ind = atendimento no PEC (tb_atend_prof) no grupo de prontuários da Gestante, por tipo de atendimento;
--   col_pec = atividade coletiva do PEC (tipo 5/6, práticas 2 = flúor, 9 = escovação), participante como cidadão;
--   col_cds = ficha CDS de atividade coletiva (tipo 5/6, práticas 2/9), participante casado por CNS/CPF.
-- Mede atividades, Gestações alcançadas, CBO de 6 dígitos (TSB × ASB) e tipo de equipe da lotação. Só agregados.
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
lot as materialized (
  select l.co_ator_papel, cb.co_cbo_2002 as cbo6, te.nu_ms as tipo_eq
    from tb_lotacao l join tb_cbo cb on cb.co_cbo = l.co_cbo
    left join tb_equipe e on e.co_seq_equipe = l.co_equipe
    left join tb_tipo_equipe te on te.co_seq_tipo_equipe = e.tp_equipe
   where left(cb.co_cbo_2002, 4) in ('2232', '3224')
),
ap0 as materialized (  -- atendimentos desde 2021, lidos em sequência; materializar evita milhões de buscas
                       -- aleatórias por índice em tb_atend_prof (7 GB), que estouravam o statement_timeout
  select co_seq_atend_prof, co_atend, co_lotacao, dt_inicio, tp_atend_prof, tp_participacao_cidadao, st_cancelado
    from tb_atend_prof where dt_inicio >= date '2021-01-01'
),
icand as materialized (
  select pr.co_prontuario_grupo as grp, ap.dt_inicio::date as dt, ap.co_seq_atend_prof as id, ap.tp_atend_prof,
         lot.cbo6, lot.tipo_eq
    from ap0 ap
    join lot on lot.co_ator_papel = ap.co_lotacao
    join tb_atend a on a.co_seq_atend = ap.co_atend
    join tb_prontuario pr on pr.co_seq_prontuario = a.co_prontuario
   where ap.dt_inicio >= date '2021-01-01'
),
ind as materialized (
  select g.gid, i.id, i.tp_atend_prof, i.cbo6, i.tipo_eq
    from icand i join gest g on g.grp = i.grp and i.dt between g.dum and g.fim
),
pcand as materialized (
  select pr.co_prontuario_grupo as grp, ac.dt_atividade_coletiva::date as dt, ac.co_seq_atividade_coletiva as id,
         lot.cbo6, lot.tipo_eq
    from tb_atividade_coletiva ac
    join lot on lot.co_ator_papel = ac.co_lotacao_responsavel
    join tb_ativ_col_registro_particip rp on rp.co_atividade_coletiva = ac.co_seq_atividade_coletiva
    join tb_prontuario pr on pr.co_cidadao = coalesce(rp.co_cidadao_participante, rp.co_cidadao)
   where ac.co_tipo_atividade in (5, 6)
     and exists (select 1 from rl_ativ_col_pratica_saude ps
                  where ps.co_atividade_coletiva = ac.co_seq_atividade_coletiva and ps.co_pratica_saude in (2, 9))
),
col_pec as materialized (
  select g.gid, p.id, p.cbo6, p.tipo_eq from pcand p join gest g on g.grp = p.grp and p.dt between g.dum and g.fim
),
cds as materialized (
  select f.co_seq_cds_ficha_ativ_col as id, f.dt_ativ_col::date as dt
    from tb_cds_ficha_ativ_col f
   where f.tp_cds_ativ_col in (5, 6) and f.dt_ativ_col >= date '2021-01-01'
     and exists (select 1 from rl_cds_ficha_ativ_col_pratica p
                  where p.co_cds_ficha_ativ_col = f.co_seq_cds_ficha_ativ_col and p.co_cds_ativ_col_pratica in (2, 9))
),
cds_part as materialized (
  select cds.id, cds.dt, ci.co_seq_cidadao
    from cds join tb_cds_ativ_col_participante p on p.co_cds_ficha_ativ_col = cds.id
    join tb_cidadao ci on ci.nu_cns = p.nu_cartao_sus
  union
  select cds.id, cds.dt, ci.co_seq_cidadao
    from cds join tb_cds_ativ_col_participante p on p.co_cds_ficha_ativ_col = cds.id
    join tb_cidadao ci on ci.nu_cpf = p.nu_cpf_cidadao
),
ccand as materialized (
  select distinct pr.co_prontuario_grupo as grp, cp.dt, cp.id
    from cds_part cp join tb_prontuario pr on pr.co_cidadao = cp.co_seq_cidadao
),
col_cds as materialized (
  select distinct g.gid, c.id from ccand c join gest g on g.grp = c.grp and c.dt between g.dum and g.fim
),
m as (
  select '01 ind: atividades por tipo de atendimento' as medida, tp_atend_prof::text as valor, count(*) as n from ind group by 2
  union all select '02 ind: atividades por CBO', cbo6, count(*) from ind group by 2
  union all select '03 ind: atividades por tipo de equipe da lotação', coalesce(tipo_eq, 'sem equipe'), count(*) from ind group by 2
  union all select '04 ind: Gestações com >= 1', 'total', count(distinct gid) from ind
  union all select '05 ind: Gestações com >= 1, só lotação eSF/eAP', 'total', count(distinct gid) from ind where tipo_eq in ('70', '76')
  union all select '06 ind: Gestações com >= 1, sem ASB (322415/322430)', 'total', count(distinct gid) from ind where cbo6 not in ('322415', '322430')
  union all select '07 col_pec: participações', 'total', count(*) from col_pec
  union all select '08 col_pec: Gestações com >= 1', 'total', count(distinct gid) from col_pec
  union all select '09 col_cds: fichas 5/6 com flúor/escovação desde 2021', 'total', count(*) from cds
  union all select '10 col_cds: participações casadas com Gestação', 'total', count(*) from col_cds
  union all select '11 col_cds: Gestações com >= 1', 'total', count(distinct gid) from col_cds
  union all select '12 coletiva sem atendimento individual: Gestações', 'total',
         count(distinct gid) from (select gid from col_pec union select gid from col_cds) x
          where gid not in (select gid from ind)
  union all select '13 Gestações carregadas', 'total', count(*) from gest
)
select * from m order by medida, valor;
