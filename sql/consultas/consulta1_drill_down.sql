-- Consulta 1 - Drill-down Região -> Bairro (Esquema estrela 1, FatoAcompanhamento)
-- Faixa de anos: 2022 a 2025.
-- prop_alto_risco = % de "Alto risco" entre as gestações com risco informado.

-- Nível 1: região, com detalhe por ano (linha com ano nulo = total do período)
select
    l.regiao,
    d.ano,
    sum(f.acompanhamento) as qtd_acompanhamentos,
    round(100 * avg((c.risco = 'Alto risco')::int)
        filter (where c.risco <> 'Não informado'), 1) as prop_alto_risco
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade l using (lugarkey)
    join dw.dim_caracteristicas c using (caracterkey)
where d.ano between 2022 and 2025
group by l.regiao, rollup (d.ano)
order by l.regiao, d.ano;

-- Nível 2 (drill-down): bairros de cada região
select
    l.regiao,
    l.bairro,
    sum(f.acompanhamento) as qtd_acompanhamentos,
    round(100 * avg((c.risco = 'Alto risco')::int)
        filter (where c.risco <> 'Não informado'), 1) as prop_alto_risco
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade l using (lugarkey)
    join dw.dim_caracteristicas c using (caracterkey)
where d.ano between 2022 and 2025
group by l.regiao, l.bairro
order by l.regiao, qtd_acompanhamentos desc;
