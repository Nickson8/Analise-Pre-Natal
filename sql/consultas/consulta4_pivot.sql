-- Consulta 4 - Pivot (estrela 1, FatoAcompanhamento)
-- % de gravidezes não planejadas (entre as com planejamento informado)
-- por região x escolaridade x faixa etária, 2022 a 2025.
-- Só gestações "Parto" e "Não informado" (ADR 0003).
-- Executar no psql (\crosstabview faz o pivoteamento).
create temp view cubo as
select
    l.regiao,
    e.nivelensino,
    fe.faixaetaria,
    case e.nivelensino
        when 'Nenhum' then 0 when 'Fundamental' then 1 when 'Médio' then 2 when 'Superior' then 3 else 4
    end as ord_nivel,
    min(fe.faixakey) as ord_faixa,
    coalesce(sum(f.acompanhamento) filter (where c.planejamento = 'Não'), 0) as nao_planejadas,
    sum(f.acompanhamento) as informadas,
    round(100.0 * coalesce(sum(f.acompanhamento) filter (where c.planejamento = 'Não'), 0)
        / sum(f.acompanhamento), 1) as prop_nao_planejada
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade_residencial l using (lugarkey)
    join dw.dim_escolaridade e using (esckey)
    join dw.dim_caracteristicas_gestacao c using (caracterkey)
    join dw.dim_faixa_etaria fe using (faixakey)
where d.ano between 2022 and 2025
    and c.desfecho in ('Parto', 'Não informado')
    and c.planejamento <> 'Não informado'
    and fe.faixaetaria <> 'Não informado'
    and l.regiao like 'Região %'
group by l.regiao, e.nivelensino, fe.faixaetaria;

-- Cubo completo (com o nº de gestações de cada célula)
select * from cubo order by regiao, ord_nivel, ord_faixa;

-- Visão A: (região, escolaridade) nas linhas, faixa etária nas colunas
select regiao || ' · ' || nivelensino as linha, faixaetaria, prop_nao_planejada, ord_faixa
from cubo order by regiao, ord_nivel, ord_faixa
\crosstabview linha faixaetaria prop_nao_planejada ord_faixa

-- Visão B: (escolaridade, faixa etária) nas linhas, região nas colunas
select nivelensino || ' · ' || faixaetaria as linha, regiao, prop_nao_planejada, right(regiao, 1)::int as ord_regiao
from cubo order by ord_nivel, ord_faixa, regiao
\crosstabview linha regiao prop_nao_planejada ord_regiao

-- Visão C: (região, faixa etária) nas linhas, escolaridade nas colunas
select regiao || ' · ' || faixaetaria as linha, nivelensino, prop_nao_planejada, ord_nivel
from cubo order by regiao, ord_faixa, ord_nivel
\crosstabview linha nivelensino prop_nao_planejada ord_nivel

drop view cubo;
