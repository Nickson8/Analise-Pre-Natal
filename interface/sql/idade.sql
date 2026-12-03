with params as (
    select $1::int as ano_ini, $2::int as ano_fim, 3 as n_regioes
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
    g.faixaetaria AS "Faixa etária",
    
    sum(g.acompanhamento)::float AS "Gestações",
    round(100.0 * coalesce(sum(g.acompanhamento) filter (where g.risco = 'Alto risco'), 0)
        / nullif(sum(g.acompanhamento) filter (where g.risco <> 'Não informado'), 0), 1)::float AS "Alto risco (%)",
    round(100 * avg(g.cumprea), 1)::float AS "A (%)",
    round(100 * avg(g.cumpreb), 1)::float AS "B (%)",
    round(100 * avg(g.cumpreg), 1)::float AS "G (%)",
    round(100 * avg(g.cumpreh), 1)::float AS "H (%)",
    round(100 * avg(g.cumprek), 1)::float AS "K (%)",
    round(avg(g.pontuacaoc3), 2)::float AS "Pontuação média"
from gestacoes g
     -- dice: regiões
where (case when cardinality($3::text[]) = 0 then g.regiao in (select regiao from regioes) else g.regiao = any($3) end) and g.faixaetaria <> 'Não informado'
group by g.faixaetaria
order by min(g.idadedesfecho);
