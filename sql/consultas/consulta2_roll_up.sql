-- Consulta 2 - Roll-up mês -> bimestre -> quadrimestre -> ano (Esquema estrela 2, FatoProcedimento)
-- Procedimentos por categoria e primeiras consultas de pré-natal (novas gestantes).
-- Roll-Up percorre a hierarquia da dimensão Data. A coluna nivel indica a granularidade da linha.
with proc as (
    select
        d.ano,
        d.quadrimestre,
        d.bimestre,
        d.mes,
        t.categoria,
        d.data = min(d.data) over (partition by f.idgestacao, t.categoria) as primeira
    from dw.fato_procedimento f
        join dw.dim_data d using (datakey)
        join dw.dim_tipo_procedimento t using (prockey)
)
select
    case
        when grouping(mes) = 0 then 'mes'
        when grouping(bimestre) = 0 then 'bimestre'
        when grouping(quadrimestre) = 0 then 'quadrimestre'
        else 'ano'
    end as nivel,
    ano,
    quadrimestre,
    bimestre,
    mes,
    count(*) filter (where categoria = 'Consulta de pré-natal') as consultas_prenatal,
    count(*) filter (where categoria = 'Exame') as exames,
    count(*) filter (where categoria = 'Saúde bucal') as saude_bucal,
    count(*) as total_procedimentos,
    count(*) filter (where categoria = 'Consulta de pré-natal' and primeira) as primeiras_consultas
from proc
group by rollup (ano, quadrimestre, bimestre, mes)
having grouping(ano) = 0 -- descarta o total geral
order by ano, quadrimestre nulls first, bimestre nulls first, mes nulls first;
