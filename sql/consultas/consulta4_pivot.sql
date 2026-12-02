-- Consulta 4 - Pivot (Esquema estrela 1, FatoAcompanhamento)
-- % de gravidez não planejadas (considera apenas as com planejamento informado)
-- por região x escolaridade x faixa etária, 2022 a 2025.
-- Visão A: (região, escolaridade) nas linhas, faixa etária nas colunas
-- Visão B: (escolaridade, faixa etária) nas linhas, região nas colunas
select
    l.regiao,
    e.nivelensino,
    c.faixaetaria,
    l.regiao || ' · ' || e.nivelensino as linha_a,
    e.nivelensino || ' · ' || c.faixaetaria as linha_b,
    count(*) filter (where c.planejamento = 'Não') as nao_planejadas,
    count(*) filter (where c.planejamento <> 'Não informado') as informadas,
    round(100 * avg((c.planejamento = 'Não')::int)
        filter (where c.planejamento <> 'Não informado'), 1) as prop_nao_planejada
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade l using (lugarkey)
    join dw.dim_escolaridade e using (esckey)
    join dw.dim_caracteristicas c using (caracterkey)
where d.ano between 2022 and 2025
    and l.regiao like 'Região %'
    and e.nivelensino in ('Fundamental', 'Médio', 'Superior', 'Não informado')
group by l.regiao, e.nivelensino, c.faixaetaria
order by l.regiao, e.nivelensino, min(f.idadedesfecho);

\crosstabview linha_a faixaetaria prop_nao_planejada
\crosstabview linha_b regiao prop_nao_planejada
