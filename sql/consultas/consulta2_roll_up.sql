-- Consulta 2 - Roll-up mês -> bimestre -> quadrimestre -> ano (estrela 2, FatoProcedimento)
-- Procedimentos por categoria e primeiras consultas de pré-natal (novas gestações).
-- Mede volume de serviço, por isso inclui procedimentos de todas as gestações.
-- Começa em 2022: em 2021 só há procedimentos de gestações terminadas a partir de 2022 (ADR 0004).
-- Quantidades por SOMA(qtdProcedimentos), nunca COUNT (ADR 0011).
-- A coluna nivel indica a granularidade da linha.
with proc as (
    select
        d.ano,
        d.quadrimestre,
        d.bimestre,
        d.mes,
        t.categoria,
        f.qtdprocedimentos,
        -- calculada antes do filtro de ano, para achar a primeira consulta verdadeira
        d.dia = min(d.dia) over (partition by f.idgestacao, t.categoria) as primeira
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
    coalesce(sum(qtdprocedimentos) filter (where categoria = 'Consulta de pré-natal'), 0) as consultas,
    coalesce(sum(qtdprocedimentos) filter (where categoria = 'Teste rápido'), 0) as testes_rapidos,
    coalesce(sum(qtdprocedimentos) filter (where categoria = 'Exame laboratorial'), 0) as exames_laboratoriais,
    coalesce(sum(qtdprocedimentos) filter (where categoria = 'Saúde bucal'), 0) as saude_bucal,
    sum(qtdprocedimentos) as total_procedimentos,
    -- há no máximo uma consulta por gestação por dia (ADR 0003)
    coalesce(sum(qtdprocedimentos) filter (where categoria = 'Consulta de pré-natal' and primeira), 0) as primeiras_consultas
from proc
where ano >= 2022
group by rollup (ano, quadrimestre, bimestre, mes)
having grouping(ano) = 0 -- descarta o total geral
order by ano, quadrimestre nulls first, bimestre nulls first, mes nulls first;
