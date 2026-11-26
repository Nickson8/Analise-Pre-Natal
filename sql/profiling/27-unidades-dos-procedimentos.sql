-- Unidades de saúde que aparecem nos Procedimentos aceitos (regras finais de consultas-bucal.md e exames.md),
-- nas Gestações carregadas. Uma linha por unidade da dimensão do PEC (tb_dim_unidade_saude), com o CNES,
-- o nome, o tipo vindo de tb_unidade_saude (casada pelo nu_cnes) e as contagens:
--   consulta = (Gestação, dia) de A/B; bucal = registros de K; exame = (Gestação, SIGTAP, dia) de G/H;
--   primeira = Gestações cuja primeira Consulta de pré-natal foi nessa unidade (unidade de FatoAcompanhamento).
-- Mede também, nos exames, os (Gestação, SIGTAP, dia) com mais de uma unidade e os sem unidade.
-- Unidades são estabelecimentos, não pessoas: listar por unidade é agregado. Só agregados.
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
eq as materialized (
  select de.co_seq_dim_equipe, min(te.nu_ms) as tipo_eq
    from tb_dim_equipe de join tb_equipe e on e.nu_ine = de.nu_ine
    join tb_tipo_equipe te on te.co_seq_tipo_equipe = e.tp_equipe
   group by 1
),
fcod as materialized (
  select distinct p.co_fat_atd_ind
    from tb_fat_atd_ind_problemas p
    left join tb_dim_ciap c on c.co_seq_dim_ciap = p.co_dim_ciap
    left join tb_dim_cid d on d.co_seq_dim_cid = p.co_dim_cid
   where p.co_dim_tempo >= 20210101
     and (c.nu_ciap in ('W03', 'W78', 'W79', 'W81', 'W84', 'W85', 'ABP001')
      or d.nu_cid ~ '^(O1[0-6]|O2[0-689]|O3[0-6]|O4[013-8]|O75[23]|O98|O99[0-7]|Z321|Z3[3-6]|Z640)')
),
cod (co_proced, sigtap, agravo, tipo, classe) as (values
  ('0214010040','0214010040','HIV','TR','nota'), ('0214010279','0214010279','HIV','TR','nota'),
  ('0214010058','0214010058','HIV','TR','nota'), ('ABPG024','0214010058','HIV','TR','nota'),
  ('ABPG023','0214010040','HIV','TR','nota'),
  ('0213010780','0213010780','HIV','exame','nota'), ('0213010500','0213010500','HIV','exame','nota'),
  ('0202030300','0202030300','HIV','exame','nota'), ('ABEX018','0202030300','HIV','exame','nota'),
  ('0214010074','0214010074','Sífilis','TR','nota'), ('ABPG026','0214010074','Sífilis','TR','nota'),
  ('0214010082','0214010082','Sífilis','TR','nota'), ('0214010252','0214010252','Sífilis','TR','nota'),
  ('0202031098','0202031098','Sífilis','exame','nota'), ('0202031110','0202031110','Sífilis','exame','nota'),
  ('ABEX019','0202031110','Sífilis','exame','nota'), ('0202031179','0202031179','Sífilis','exame','nota'),
  ('0214010104','0214010104','Hepatite B','TR','nota'),
  ('0214010236','0214010236','Hepatite B','TR','nota'), ('0202030784','0202030784','Hepatite B','exame','nota'),
  ('0202030970','0202030970','Hepatite B','exame','nota'), ('0213010208','0213010208','Hepatite B','exame','nota'),
  ('0214010090','0214010090','Hepatite C','TR','nota'), ('ABPG025','0214010090','Hepatite C','TR','nota'),
  ('0214010309','0214010309','Hepatite C','TR','nota'),
  ('0202030059','0202030059','Hepatite C','exame','nota'), ('0202030679','0202030679','Hepatite C','exame','nota')
),
d as materialized (
  select dp.co_seq_dim_procedimento as id, cod.sigtap from tb_dim_procedimento dp join cod on cod.co_proced = dp.co_proced
),
cand as materialized (  -- registros candidatos das três práticas, ainda sem a Gestação
  select 'AB' as pratica, 'FAI' as fonte, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_tp_particip_cidadao as particip,
         f.co_dim_equipe_1 as co_dim_equipe, f.co_dim_unidade_saude_1 as unid, false as escuta, null::text as sigtap
    from tb_fat_atendimento_individual f
    join fcod on fcod.co_fat_atd_ind = f.co_seq_fat_atd_ind
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235')
  union all
  select 'K', 'odonto', f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_tp_particip_cidadao, f.co_dim_equipe_1,
         f.co_dim_unidade_saude_1, f.co_dim_tipo_atendimento = 5, null
    from tb_fat_atendimento_odonto f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
  union all
  select 'K', 'MIP', f.co_fat_cidadao_pec, f.co_dim_tempo, null, f.co_dim_equipe, f.co_dim_unidade_saude, false, null
    from tb_fat_proced_atend f join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2232', '3224')
  union all
  select 'GH', 'FAI', f.co_fat_cidadao_pec, f.co_dim_tempo, fa.co_dim_tp_particip_cidadao, f.co_dim_equipe_1,
         f.co_dim_unidade_saude_1, false, d.sigtap
    from tb_fat_atd_ind_procedimentos f join d on d.id = f.co_dim_procedimento_avaliado
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo_1
    left join tb_fat_atendimento_individual fa on fa.co_seq_fat_atd_ind = f.co_fat_atd_ind
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235', '2234', '3222')
  union all
  select 'GH', 'MIP', f.co_fat_cidadao_pec, f.co_dim_tempo, null, f.co_dim_equipe, f.co_dim_unidade_saude, false, d.sigtap
    from tb_fat_proced_atend_proced f join d on d.id = f.co_dim_procedimento
    join tb_dim_cbo cb on cb.co_seq_dim_cbo = f.co_dim_cbo
   where f.co_dim_tempo >= 20210101 and left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235', '2234', '3222')
),
cpron as materialized (
  select c.pratica, c.fonte, c.sigtap, pr.co_prontuario_grupo as grp, t.dt_registro::date as dt, c.particip, c.escuta,
         eq.tipo_eq, c.unid
    from cand c
    join tb_dim_tempo t on t.co_seq_dim_tempo = c.co_dim_tempo
    join tb_fat_cidadao_pec fc on fc.co_seq_fat_cidadao_pec = c.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = fc.co_cidadao
    left join eq on eq.co_seq_dim_equipe = c.co_dim_equipe
),
aceito as materialized (
  select g.gid, c.*
    from cpron c join gest g on g.grp = c.grp and c.dt between g.dum and g.fim
   where not c.escuta and coalesce(c.particip, 1) in (1, 3)
     and (c.pratica = 'GH'
       or (c.pratica = 'AB' and c.tipo_eq in ('70', '76'))
       or (c.pratica = 'K' and c.tipo_eq in ('70', '71', '76')))
),
consulta as (select distinct gid, dt, unid from aceito where pratica = 'AB'),
exame as (select distinct gid, sigtap, dt, unid from aceito where pratica = 'GH'),
primeira as (  -- unidade(s) do primeiro dia de consulta; empate no dia conta em todas
  select c.gid, c.unid from consulta c
   where c.dt = (select min(x.dt) from consulta x where x.gid = c.gid)
),
us as (  -- tb_unidade_saude por CNES (pode haver mais de uma linha por CNES)
  select lpad(btrim(u.nu_cnes), 7, '0') as cnes7, count(*) as linhas,
         string_agg(distinct coalesce(tu.no_tipo_unidade_saude, '(sem tipo)') || ' [' || coalesce(tu.co_tipo_unidade_cnes::text, '-') || ']', ' / ') as tipo
    from tb_unidade_saude u left join tb_tipo_unidade_saude tu on tu.co_seq_tipo_unidade_saude = u.tp_unidade_saude
   where u.nu_cnes is not null group by 1
),
por_u as (
  select unid, sum(consultas) as consultas, sum(bucal) as bucal, sum(exames) as exames, sum(primeiras) as primeiras
    from (
      select unid, count(*) as consultas, 0 as bucal, 0 as exames, 0 as primeiras from consulta group by unid
      union all select unid, 0, count(*), 0, 0 from aceito where pratica = 'K' group by unid
      union all select unid, 0, 0, count(*), 0 from exame group by unid
      union all select unid, 0, 0, 0, count(distinct gid) from primeira group by unid
    ) x group by unid
),
lista as (
  select '1 unidade' as bloco, coalesce(du.nu_cnes, '(nulo)') as cnes_pec,
         case when du.nu_cnes ~ '^\s*\d{1,7}\s*$' then lpad(btrim(du.nu_cnes), 7, '0') end as cnes7,
         coalesce(du.no_unidade_saude, '(sem unidade)') as unidade, us.tipo, us.linhas as linhas_us,
         p.consultas, p.bucal, p.exames, p.primeiras
    from por_u p left join tb_dim_unidade_saude du on du.co_seq_dim_unidade_saude = p.unid
    left join us on us.cnes7 = lpad(btrim(du.nu_cnes), 7, '0')
),
extra as (
  select '2 exames' as bloco, 'Procedimentos de exame (Gestação, SIGTAP, dia)' as cnes_pec, null::text as cnes7, null::text as unidade,
         null::text as tipo, null::bigint as linhas_us, null::numeric as consultas, null::numeric as bucal,
         count(*)::numeric as exames, null::numeric as primeiras
    from (select distinct gid, sigtap, dt from exame) y
  union all
  select '2 exames', 'com mais de uma unidade no mesmo dia', null, null, null, null, null, null, count(*), null
    from (select gid, sigtap, dt from exame group by 1, 2, 3 having count(distinct unid) > 1) y
  union all
  select '2 exames', 'com unidade nula', null, null, null, null, null, null, count(*), null from exame where unid is null
  union all
  select '3 consultas', '(Gestação, dia) com mais de uma unidade', null, null, null, null,
         count(*), null, null, null
    from (select gid, dt from consulta group by 1, 2 having count(distinct unid) > 1) y
  union all
  select '3 consultas', 'Gestações com empate de unidade no 1º dia', null, null, null, null,
         count(*), null, null, null
    from (select gid from primeira group by gid having count(distinct unid) > 1) y
)
select * from lista union all select * from extra
order by bloco, consultas desc nulls last, exames desc nulls last, cnes_pec;
