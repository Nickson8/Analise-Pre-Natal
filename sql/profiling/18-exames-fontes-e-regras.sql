-- Exames e testes de sífilis, HIV e hepatites B/C (boas práticas G e H) nas Gestações carregadas.
-- Fontes medidas (fatos): tb_fat_atd_ind_procedimentos (avaliado e solicitado), tb_fat_proced_atend_proced (MIP)
-- e tb_fat_atend_odonto_proced. tb_fat_atd_ind_exames não tem nenhum desses códigos (medido à parte).
-- Classes de código: 'nota' = 21 SIGTAP do Quadro 07 sem anti-HTLV, com os códigos AB convertidos
-- (ABEX018/019, ABPG023-026); 'novo' = SIGTAP 2024+ por população (geral/gestante) fora da lista;
-- 'confirmatorio' = outros exames do agravo; 'parceiro' = códigos de parceiro/parceria; 'fora' = anti-HBs, HTLV.
-- Ligação: Gestante (grupo de prontuários) + janela DUM → fim. Data = data do registro (co_dim_tempo).
-- G = os 4 agravos com IG <= 13s6d (dt - DUM <= 97); H = sífilis e HIV com IG >= 28s (dt - DUM >= 196).
-- Só agregados.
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
  ('0214010104','0214010104','Hepatite B','TR','nota'), ('0214010236','0214010236','Hepatite B','TR','nota'),
  ('0202030784','0202030784','Hepatite B','exame','nota'), ('0202030970','0202030970','Hepatite B','exame','nota'),
  ('0213010208','0213010208','Hepatite B','exame','nota'),
  ('0214010090','0214010090','Hepatite C','TR','nota'), ('ABPG025','0214010090','Hepatite C','TR','nota'),
  ('0214010309','0214010309','Hepatite C','TR','nota'),
  ('0202030059','0202030059','Hepatite C','exame','nota'), ('0202030679','0202030679','Hepatite C','exame','nota'),
  ('0214010228','0214010228','Hepatite B','TR','novo'), ('0214010295','0214010295','Hepatite C','TR','novo'),
  ('0202031381','0202031381','Sífilis','exame','novo'), ('0202031390','0202031390','Sífilis','exame','novo'),
  ('0202031446','0202031446','Hepatite B','exame','novo'), ('0202031454','0202031454','Hepatite B','exame','novo'),
  ('0202031470','0202031470','Hepatite C','exame','novo'), ('0202031489','0202031489','Hepatite C','exame','novo'),
  ('0202031500','0202031500','HIV','exame','novo'), ('0202031519','0202031519','HIV','exame','novo'),
  ('0202030040','0202030040','HIV','exame','confirmatorio'), ('0202030296','0202030296','HIV','exame','confirmatorio'),
  ('0202031020','0202031020','HIV','exame','confirmatorio'), ('0213010011','0213010011','HIV','exame','confirmatorio'),
  ('0202031128','0202031128','Sífilis','exame','confirmatorio'), ('0202031136','0202031136','Sífilis','exame','confirmatorio'),
  ('0202031411','0202031411','Sífilis','exame','confirmatorio'), ('0202031420','0202031420','Sífilis','exame','confirmatorio'),
  ('0202030890','0202030890','Hepatite B','exame','confirmatorio'), ('0202031080','0202031080','Hepatite C','exame','confirmatorio'),
  ('0214010244','0214010244','Hepatite B','TR','parceiro'), ('0214010260','0214010260','Sífilis','TR','parceiro'),
  ('0214010287','0214010287','HIV','TR','parceiro'), ('0214010317','0214010317','Hepatite C','TR','parceiro'),
  ('0202031403','0202031403','Sífilis','exame','parceiro'), ('0202031438','0202031438','Sífilis','exame','parceiro'),
  ('0202031462','0202031462','Hepatite B','exame','parceiro'), ('0202031497','0202031497','Hepatite C','exame','parceiro'),
  ('0202031527','0202031527','HIV','exame','parceiro'),
  ('0202030636','0202030636','Hepatite B','exame','fora'), ('0202030318','0202030318','HTLV','exame','fora'),
  ('0202031535','0202031535','HTLV','exame','fora'), ('0202031543','0202031543','HTLV','exame','fora')
),
d as materialized (
  select dp.co_seq_dim_procedimento as id, cod.* from tb_dim_procedimento dp join cod on cod.co_proced = dp.co_proced
),
cand as materialized (  -- registros candidatos, ainda sem a Gestação
  select 'FAI avaliado' as fonte, f.co_fat_atd_ind as fai, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_cbo_1 as cbo, f.co_dim_procedimento_avaliado as proc
    from tb_fat_atd_ind_procedimentos f join d on d.id = f.co_dim_procedimento_avaliado where f.co_dim_tempo >= 20210101
  union all
  select 'FAI solicitado', f.co_fat_atd_ind, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_cbo_1, f.co_dim_procedimento_solicitado
    from tb_fat_atd_ind_procedimentos f join d on d.id = f.co_dim_procedimento_solicitado where f.co_dim_tempo >= 20210101
  union all
  select 'MIP', null, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_cbo, f.co_dim_procedimento
    from tb_fat_proced_atend_proced f join d on d.id = f.co_dim_procedimento where f.co_dim_tempo >= 20210101
  union all
  select 'odonto', null, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_cbo_1, f.co_dim_procedimento
    from tb_fat_atend_odonto_proced f join d on d.id = f.co_dim_procedimento where f.co_dim_tempo >= 20210101
),
cpron as materialized (
  select c.fonte, d.co_proced as cod_origem, d.sigtap, d.agravo, d.tipo, d.classe, pr.co_prontuario_grupo as grp, t.dt_registro::date as dt,
         left(cb.nu_cbo, 4) in ('2231', '2251', '2252', '2253', '2235', '2234', '3222') as cbo_ok,
         coalesce(fa.co_dim_tp_particip_cidadao, 1) in (1, 3) as presencial
    from cand c
    join d on d.id = c.proc
    join tb_dim_tempo t on t.co_seq_dim_tempo = c.co_dim_tempo
    join tb_fat_cidadao_pec fc on fc.co_seq_fat_cidadao_pec = c.co_fat_cidadao_pec
    join tb_prontuario pr on pr.co_cidadao = fc.co_cidadao
    left join tb_dim_cbo cb on cb.co_seq_dim_cbo = c.cbo
    left join tb_fat_atendimento_individual fa on fa.co_seq_fat_atd_ind = c.fai
),
r as materialized (
  select g.gid, c.*, c.dt - g.dum as ig_dias
    from cpron c join gest g on g.grp = c.grp and c.dt between g.dum and g.fim
),
-- cenários de G/H: cada um é um filtro sobre r
cen (ordem, cenario) as (values
  (1, 'Nota: lista + AB, avaliado/TR (FAI avaliado, MIP), CBO, presencial'),
  (2, 'Nota sem filtro presencial'),
  (3, 'Nota sem filtro de CBO'),
  (4, 'Nota + códigos novos (2024+)'),
  (5, 'Nota + novos + confirmatórios'),
  (6, 'Nota + exames só solicitados'),
  (7, 'Nota sem conversão dos códigos AB')
),
rc as (
  select cen.ordem, cen.cenario, r.* from r cross join cen
   where case cen.ordem
     when 1 then classe = 'nota' and fonte in ('FAI avaliado', 'MIP') and cbo_ok and presencial
     when 2 then classe = 'nota' and fonte in ('FAI avaliado', 'MIP') and cbo_ok
     when 3 then classe = 'nota' and fonte in ('FAI avaliado', 'MIP', 'odonto') and presencial
     when 4 then classe in ('nota', 'novo') and fonte in ('FAI avaliado', 'MIP') and cbo_ok and presencial
     when 5 then classe in ('nota', 'novo', 'confirmatorio') and fonte in ('FAI avaliado', 'MIP') and cbo_ok and presencial
     when 6 then classe = 'nota' and fonte in ('FAI avaliado', 'FAI solicitado', 'MIP') and cbo_ok and presencial
     when 7 then classe = 'nota' and cod_origem = sigtap and fonte in ('FAI avaliado', 'MIP') and cbo_ok and presencial
   end
),
porg as (
  select ordem, cenario, gid,
         count(distinct agravo) filter (where ig_dias <= 97 and agravo in ('HIV','Sífilis','Hepatite B','Hepatite C')) = 4 as g,
         count(distinct agravo) filter (where ig_dias >= 196 and agravo in ('HIV','Sífilis')) = 2 as h,
         bool_or(ig_dias <= 97 and agravo = 'HIV') as g_hiv, bool_or(ig_dias <= 97 and agravo = 'Sífilis') as g_sif,
         bool_or(ig_dias <= 97 and agravo = 'Hepatite B') as g_hb, bool_or(ig_dias <= 97 and agravo = 'Hepatite C') as g_hc,
         bool_or(ig_dias >= 196 and agravo = 'HIV') as h_hiv, bool_or(ig_dias >= 196 and agravo = 'Sífilis') as h_sif
    from rc group by 1, 2, 3
),
m as (
  select '1 fonte × classe' as bloco, fonte || ' | ' || classe || ' | ' || agravo as medida,
         count(*) as registros, count(distinct gid) as gestacoes from r group by fonte, classe, agravo
  union all
  select '2 cenário ' || ordem, cenario || ' | G', null, count(*) filter (where g) from porg group by ordem, cenario
  union all
  select '2 cenário ' || ordem, cenario || ' | H', null, count(*) filter (where h) from porg group by ordem, cenario
  union all
  select '3 agravo (cenário 1)', x.k, null, x.n from (
    select 'G HIV' as k, count(*) filter (where g_hiv) as n from porg where ordem = 1
    union all select 'G Sífilis', count(*) filter (where g_sif) from porg where ordem = 1
    union all select 'G Hepatite B', count(*) filter (where g_hb) from porg where ordem = 1
    union all select 'G Hepatite C', count(*) filter (where g_hc) from porg where ordem = 1
    union all select 'H HIV', count(*) filter (where h_hiv) from porg where ordem = 1
    union all select 'H Sífilis', count(*) filter (where h_sif) from porg where ordem = 1
    union all select 'qualquer registro', count(*) from porg where ordem = 1) x
  union all
  select '4 trimestre (cenário 1)', agravo || ' | ' || case when ig_dias <= 97 then '1º' when ig_dias < 196 then '2º' else '3º' end,
         count(*), count(distinct gid) from rc where ordem = 1 group by 2
  union all
  select '5 duplicidade (cenário 1)', 'mesmo SIGTAP, Gestação e dia em FAI e MIP', count(*), count(distinct gid)
    from (select gid, sigtap, dt from rc where ordem = 1 group by 1, 2, 3
           having count(distinct fonte) > 1) x
  union all
  select '5 duplicidade (cenário 1)', 'registros a mais que (Gestação, SIGTAP, dia)', count(*) - (select count(*) from (select distinct gid, sigtap, dt from rc where ordem = 1) y), null
    from rc where ordem = 1
  union all
  select '6 Gestações carregadas', 'total', null, count(*) from gest
)
select * from m order by bloco, medida;
