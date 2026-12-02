-- Consulta 6 - Roll-up quadrimestre -> ano, com drill-across (FatoAcompanhamento + FatoProcedimento)
-- Pontuação C3 parcial média (0 a 46) das gestantes e puérperas ativas em cada período, entre as
-- residentes em São Carlos, com os pontos obtidos até o fim do período (Nota C3, item 4.1; ADR 0012).
-- Entra no período a Gestação que, em algum dia dele, estava entre o 1º Procedimento e a data de
-- referência + 42 dias (puerpério). Gestações em curso contam; com aborto, não.
-- A mesma Gestação conta em vários períodos: a medida é semiaditiva, por isso o ano é recalculado,
-- nunca somado a partir dos quadrimestres.
-- O último período só vai até a data de corte (12/05/2026). Linha com quadrimestre nulo = ano.
with params as (
    select date '2026-05-12' as data_corte
),
periodos as (
    select d.ano, d.quadrimestre, min(d.dia) as inicio, least(max(d.dia), p.data_corte) as fim
    from dw.dim_data d
        cross join params p
    where d.ano >= 2022 and d.dia <= p.data_corte
    group by d.ano, rollup (d.quadrimestre), p.data_corte
),
eventos as (
    select f.idgestacao, d.dia, f.trimestregestacional, t.grupo, t.agravo, f.qtdprocedimentos
    from dw.fato_procedimento f
        join dw.dim_data d using (datakey)
        join dw.dim_tipo_procedimento t using (prockey)
),
inicio_gestacao as (
    select
        idgestacao,
        min(dia) as primeiro_procedimento,
        min(dia) filter (where grupo = 'Consulta de pré-natal') as primeira_consulta
    from eventos
    group by idgestacao
),
gestacoes as (
    select
        f.idgestacao,
        f.acompanhamento,
        f.cumprea,
        i.primeira_consulta,
        coalesce(i.primeiro_procedimento, d.dia) as inicio,
        d.dia + 42 as fim
    from dw.fato_acompanhamento f
        join dw.dim_data d using (datakey)
        join dw.dim_caracteristicas_gestacao c using (caracterkey)
        join dw.dim_localidade_residencial l using (lugarkey)
        left join inicio_gestacao i using (idgestacao)
    where c.desfecho <> 'Aborto'
        and l.estado = 'São Paulo' and l.cidade = 'São Carlos'
),
praticas as (
    select
        p.ano,
        p.quadrimestre,
        g.idgestacao,
        g.acompanhamento,
        (g.cumprea = 1 and g.primeira_consulta <= p.fim)::int as a,
        (coalesce(sum(e.qtdprocedimentos) filter (where e.grupo = 'Consulta de pré-natal'), 0) >= 7)::int as b,
        (count(distinct e.agravo) filter (where e.trimestregestacional = 1
            and e.agravo in ('Sífilis', 'HIV', 'Hepatite B', 'Hepatite C')) = 4)::int as g,
        (count(distinct e.agravo) filter (where e.trimestregestacional = 3
            and e.agravo in ('Sífilis', 'HIV')) = 2)::int as h,
        (coalesce(sum(e.qtdprocedimentos) filter (where e.grupo = 'Saúde bucal'), 0) >= 1)::int as k
    from periodos p
        join gestacoes g on g.inicio <= p.fim and g.fim >= p.inicio
        left join eventos e on e.idgestacao = g.idgestacao and e.dia <= p.fim
    group by p.ano, p.quadrimestre, p.fim, g.idgestacao, g.acompanhamento, g.cumprea, g.primeira_consulta
)
select
    ano,
    quadrimestre,
    round(avg(10 * coalesce(a, 0) + 9 * (b + g + h + k)), 2) as media_c3,
    sum(acompanhamento) as gestacoes,
    round(100 * avg(coalesce(a, 0)), 1) as prop_a,
    round(100 * avg(b), 1) as prop_b,
    round(100 * avg(g), 1) as prop_g,
    round(100 * avg(h), 1) as prop_h,
    round(100 * avg(k), 1) as prop_k
from praticas
group by ano, quadrimestre
order by ano, quadrimestre nulls last;
