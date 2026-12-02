-- Consulta 3 - Slice and dice, apenas dice (estrela 1, FatoAcompanhamento)
-- Dice: faixa de anos (2022 a 2025) e as 3 regiões com menor pontuação C3 parcial média nela.
-- Só gestações "Parto" e "Não informado" (ADR 0003).
-- Compara, por faixa etária, alto risco, % de cumprimento de A, B, G, H e K e pontuação média.
with params as (
    select 2022 as ano_ini, 2025 as ano_fim, 3 as n_regioes
),
gestacoes as (
    select
        f.*,
        l.regiao,
        c.risco,
        fe.faixaetaria
    from dw.fato_acompanhamento f
        join dw.dim_data d using (datakey)
        join dw.dim_localidade_residencial l using (lugarkey)
        join dw.dim_caracteristicas_gestacao c using (caracterkey)
        join dw.dim_faixa_etaria fe using (faixakey)
        cross join params p
    where d.ano between p.ano_ini and p.ano_fim -- dice: anos
        and c.desfecho in ('Parto', 'Não informado')
        and l.regiao like 'Região %'
),
regioes as (
    select regiao
    from gestacoes
    group by regiao
    order by avg(pontuacaoc3)
    limit (select n_regioes from params)
)
select
    g.faixaetaria,
    (select string_agg(regiao, ', ' order by regiao) from regioes) as regioes,
    sum(g.acompanhamento) as qtd_acompanhamentos,
    round(100.0 * coalesce(sum(g.acompanhamento) filter (where g.risco = 'Alto risco'), 0)
        / nullif(sum(g.acompanhamento) filter (where g.risco <> 'Não informado'), 0), 1) as prop_alto_risco,
    round(100 * avg(g.cumprea), 1) as prop_a,
    round(100 * avg(g.cumpreb), 1) as prop_b,
    round(100 * avg(g.cumpreg), 1) as prop_g,
    round(100 * avg(g.cumpreh), 1) as prop_h,
    round(100 * avg(g.cumprek), 1) as prop_k,
    round(avg(g.pontuacaoc3), 2) as media_c3
from gestacoes g
    join regioes r using (regiao) -- dice: regiões
where g.faixaetaria <> 'Não informado'
group by g.faixaetaria
order by min(g.idadedesfecho);
