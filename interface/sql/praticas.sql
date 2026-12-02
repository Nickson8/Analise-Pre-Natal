WITH gestacoes AS (
  SELECT a.*, l.regiao FROM dw.fato_acompanhamento a
  JOIN dw.dim_data d USING (datakey)
  JOIN dw.dim_localidade_residencial l USING (lugarkey)
  JOIN dw.dim_caracteristicas_gestacao c USING (caracterkey)
  WHERE d.ano BETWEEN $1 AND $2 AND c.desfecho IN ('Parto','Não informado') AND l.cidade='São Carlos'
), acompanhamento AS (
  SELECT regiao, sum(acompanhamento) AS n, round(avg(pontuacaoc3),2)::float AS "Pontuação média",
    round(100*avg(cumprea),1)::float AS "A (%)", round(100*avg(cumpreb),1)::float AS "B (%)",
    round(100*avg(cumpreg),1)::float AS "G (%)", round(100*avg(cumpreh),1)::float AS "H (%)",
    round(100*avg(cumprek),1)::float AS "K (%)"
  FROM gestacoes GROUP BY regiao
), eventos AS (
  SELECT g.regiao,t.categoria,sum(p.qtdprocedimentos) AS total FROM gestacoes g
  JOIN dw.fato_procedimento p USING (idgestacao)
  JOIN dw.dim_tipo_procedimento t USING (prockey) GROUP BY 1,2
)
SELECT a.regiao AS "Região",cat.categoria AS "Categoria",a.n::int AS "Gestações",
  round(coalesce(e.total,0)::numeric/a.n,2)::float AS "Procedimentos por gestação",
  a."Pontuação média",a."A (%)",a."B (%)",a."G (%)",a."H (%)",a."K (%)"
FROM acompanhamento a CROSS JOIN (SELECT DISTINCT categoria FROM dw.dim_tipo_procedimento) cat
LEFT JOIN eventos e ON e.regiao=a.regiao AND e.categoria=cat.categoria ORDER BY 1,2
