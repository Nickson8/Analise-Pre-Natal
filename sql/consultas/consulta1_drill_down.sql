-- Consulta 1 - Drill-down região -> bairro (estrela 1, FatoAcompanhamento)
-- Residentes em São Carlos, 2022 a 2025.
-- Só gestações "Parto" e "Não informado": as análises padrão excluem aborto e em curso (ADR 0003).
-- Agrupa pelo caminho completo da hierarquia de Localidade Residencial (ADR 0011).
-- prop_alto_risco = % de "Alto risco" entre as gestações com risco informado.

-- Nível 1: região, com detalhe por ano (linha com ano nulo = total do período)
select
    l.regiao,
    d.ano,
    sum(f.acompanhamento) as qtd_acompanhamentos,
    round(100.0 * coalesce(sum(f.acompanhamento) filter (where c.risco = 'Alto risco'), 0)
        / nullif(sum(f.acompanhamento) filter (where c.risco <> 'Não informado'), 0), 1) as prop_alto_risco
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade_residencial l using (lugarkey)
    join dw.dim_caracteristicas_gestacao c using (caracterkey)
where d.ano between 2022 and 2025
    and c.desfecho in ('Parto', 'Não informado')
    and l.estado = 'São Paulo' and l.cidade = 'São Carlos'
group by l.pais, l.estado, l.cidade, l.regiao, rollup (d.ano)
order by l.regiao, d.ano;

-- Nível 2 (drill-down): bairros de cada região
select
    l.regiao,
    l.bairro,
    sum(f.acompanhamento) as qtd_acompanhamentos,
    round(100.0 * coalesce(sum(f.acompanhamento) filter (where c.risco = 'Alto risco'), 0)
        / nullif(sum(f.acompanhamento) filter (where c.risco <> 'Não informado'), 0), 1) as prop_alto_risco
from dw.fato_acompanhamento f
    join dw.dim_data d using (datakey)
    join dw.dim_localidade_residencial l using (lugarkey)
    join dw.dim_caracteristicas_gestacao c using (caracterkey)
where d.ano between 2022 and 2025
    and c.desfecho in ('Parto', 'Não informado')
    and l.estado = 'São Paulo' and l.cidade = 'São Carlos'
group by l.pais, l.estado, l.cidade, l.regiao, l.bairro
order by l.regiao, qtd_acompanhamentos desc, l.bairro;
