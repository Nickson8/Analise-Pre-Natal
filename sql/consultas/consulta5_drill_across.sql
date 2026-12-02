-- Consulta 5 - Drill-across (Constelação: FatoAcompanhamento + FatoProcedimento)
-- procPorGestacao = procedimentos da região / gestações acompanhadas da região.
with acomp as (
    select
        l.regiao,
        sum(f.acompanhamento) as gestacoes,
        round(100 * avg(f.cumprea), 1) as prop_a,
        round(100 * avg(f.cumpreb), 1) as prop_b,
        round(100 * avg(f.cumpreg), 1) as prop_g,
        round(100 * avg(f.cumpreh), 1) as prop_h,
        round(100 * avg(f.cumprek), 1) as prop_k,
        round(avg(f.pontuacaoc3), 2) as media_c3
    from dw.fato_acompanhamento f
        join dw.dim_localidade l using (lugarkey)
    group by l.regiao
),
proc as (
    select
        l.regiao,
        count(*) filter (where t.categoria = 'Consulta de pré-natal') as consultas,
        count(*) filter (where t.categoria = 'Exame') as exames,
        count(*) filter (where t.categoria = 'Saúde bucal') as saude_bucal
    from dw.fato_procedimento p
        join dw.dim_localidade l using (lugarkey)
        join dw.dim_tipo_procedimento t using (prockey)
    group by l.regiao
)
select
    a.*,
    round(p.consultas / a.gestacoes::numeric, 2) as consultas_por_gestacao,
    round(p.exames / a.gestacoes::numeric, 2) as exames_por_gestacao,
    round(p.saude_bucal / a.gestacoes::numeric, 2) as saude_bucal_por_gestacao
from acomp a
    join proc p using (regiao)
order by a.regiao;
