-- Consulta 3 - Slice and dice (Esquema estrela 1, FatoAcompanhamento)
-- Slice: ano de referência.
-- Dice: as N regiões de residência com menor pontuação C3 parcial média nesse ano.
-- Compara, por faixa etária, alto risco, % de G, H e K e pontuação C3 média.
-- sum(cumpreX) / sum(acompanhamento) = avg(cumpreX).
with params as (
    select 2025 as ano, 3 as n_regioes
),
ano_sel as (
    select
        f.*,
        l.regiao,
        c.risco,
        c.faixaetaria
    from dw.fato_acompanhamento f
        join dw.dim_data d using (datakey)
        join dw.dim_localidade l using (lugarkey)
        join dw.dim_caracteristicas c using (caracterkey)
        cross join params p
    where d.ano = p.ano -- slice
),
regioes as (
    select regiao
    from ano_sel
    where regiao like 'Região %'
    group by regiao
    order by avg(pontuacaoc3)
    limit (select n_regioes from params)
)
select
    a.faixaetaria,
    string_agg(distinct a.regiao, ', ') as regioes,
    sum(a.acompanhamento) as qtd_acompanhamentos,
    round(100 * avg((a.risco = 'Alto risco')::int)
        filter (where a.risco <> 'Não informado'), 1) as prop_alto_risco,
    round(100 * avg(a.cumpreg), 1) as prop_g,
    round(100 * avg(a.cumpreh), 1) as prop_h,
    round(100 * avg(a.cumprek), 1) as prop_k,
    round(avg(a.pontuacaoc3), 2) as media_c3
from ano_sel a
    join regioes r using (regiao) -- dice
group by a.faixaetaria
order by min(a.idadedesfecho);
