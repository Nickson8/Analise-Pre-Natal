with gestacoes as (
    select f.*, l.regiao
    from dw.fato_acompanhamento f
        join dw.dim_localidade_residencial l using (lugarkey)
        join dw.dim_caracteristicas_gestacao c using (caracterkey)
    join dw.dim_data d using (datakey)
    where d.ano between $1 and $2 and c.desfecho in ('Parto', 'Não informado')
        and l.estado = 'São Paulo' and l.cidade = 'São Carlos'
),
acomp as (
    select
        regiao,
        sum(acompanhamento) as gestacoes,
        round(100 * avg(cumprea), 1) as prop_a,
        round(100 * avg(cumpreb), 1) as prop_b,
        round(100 * avg(cumpreg), 1) as prop_g,
        round(100 * avg(cumpreh), 1) as prop_h,
        round(100 * avg(cumprek), 1) as prop_k,
        round(avg(pontuacaoc3), 2) as media_c3
    from gestacoes
    group by regiao
),
proc as (
    select
        l.regiao,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Consulta de pré-natal') as consultas,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Exame ou teste') as exames,
        sum(p.qtdprocedimentos) filter (where t.grupo = 'Saúde bucal') as saude_bucal
    from dw.fato_procedimento p
        join dw.dim_localidade_residencial l using (lugarkey)
        join dw.dim_tipo_procedimento t using (prockey)
    where p.idgestacao in (select idgestacao from gestacoes)
    group by l.regiao
)
select
    a.regiao AS "Região", a.gestacoes::int AS "Gestações", a.media_c3::float AS "Pontuação média",
    a.prop_a::float AS "A (%)", a.prop_b::float AS "B (%)", a.prop_g::float AS "G (%)", a.prop_h::float AS "H (%)", a.prop_k::float AS "K (%)",
    round(coalesce(p.consultas, 0)::numeric / a.gestacoes, 2)::float AS "Consultas por gestação",
    round(coalesce(p.exames, 0)::numeric / a.gestacoes, 2)::float AS "Exames e testes por gestação",
    round(coalesce(p.saude_bucal, 0)::numeric / a.gestacoes, 2)::float AS "Saúde bucal por gestação"
from acomp a
    left join proc p using (regiao)
order by a.regiao;
