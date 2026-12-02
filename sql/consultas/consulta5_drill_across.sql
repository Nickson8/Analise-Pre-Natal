-- Consulta 5 - Drill-across (constelação: FatoAcompanhamento + FatoProcedimento)
-- Cada fato é agregado sozinho por região; os resultados se juntam pela Localidade Residencial.
-- Só gestações "Parto" e "Não informado" (ADR 0003); os procedimentos são os das mesmas
-- gestações, escolhidas pela dimensão degenerada idGestacao.
-- procPorGestacao = SOMA(qtdProcedimentos) / SOMA(acompanhamento) (ADR 0011).
with gestacoes as (
    select f.*, l.regiao
    from dw.fato_acompanhamento f
        join dw.dim_localidade_residencial l using (lugarkey)
        join dw.dim_caracteristicas_gestacao c using (caracterkey)
    where c.desfecho in ('Parto', 'Não informado')
        and l.estado = 'São Paulo' and l.cidade = 'São Carlos'
),
acomp as (
    select
        regiao,
        sum(acompanhamento) as gestacoes,
        round(100 * avg(cumprea), 1) as prop_a,
        round(100 * avg(cumpreb), 1) as prop_b,
        round(100 * avg(cumpreg), 1) as prop_g,
        round(100 * avg(cumpreh), 1) as prop_h,
        round(100 * avg(cumprek), 1) as prop_k,
        round(avg(pontuacaoc3), 2) as media_c3
    from gestacoes
    group by regiao
),
proc as (
    select
        l.regiao,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Consulta de pré-natal') as consultas,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Exame ou teste') as exames,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Saúde bucal') as saude_bucal
    from dw.fato_procedimento p
        join dw.dim_localidade_residencial l using (lugarkey)
        join dw.dim_tipo_procedimento t using (prockey)
    where p.idgestacao in (select idgestacao from gestacoes)
    group by l.regiao
)
select
    a.*,
    round(coalesce(p.consultas, 0)::numeric / a.gestacoes, 2) as consultas_por_gestacao,
    round(coalesce(p.exames, 0)::numeric / a.gestacoes, 2) as exames_por_gestacao,
    round(coalesce(p.saude_bucal, 0)::numeric / a.gestacoes, 2) as saude_bucal_por_gestacao
from acomp a
    left join proc p using (regiao)
order by a.regiao;
