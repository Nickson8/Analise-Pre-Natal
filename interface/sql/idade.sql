SELECT f.faixaetaria AS "Faixa etária", sum(a.acompanhamento)::int AS "Gestações",
  round(100.0*count(*) FILTER (WHERE c.risco='Alto risco')/nullif(count(*) FILTER (WHERE c.risco <> 'Não informado'),0),1)::float AS "Alto risco (%)",
  round(100*avg(a.cumpreg),1)::float AS "Testagem inicial (%)",
  round(100*avg(a.cumpreh),1)::float AS "Repetição dos testes (%)",
  round(100*avg(a.cumprek),1)::float AS "Saúde bucal (%)",
  round(avg(a.pontuacaoc3),2)::float AS "Pontuação média"
FROM dw.fato_acompanhamento a
JOIN dw.dim_data d USING (datakey)
JOIN dw.dim_caracteristicas_gestacao c USING (caracterkey)
JOIN dw.dim_faixa_etaria f USING (faixakey)
JOIN dw.dim_localidade_residencial l USING (lugarkey)
WHERE d.ano BETWEEN $1 AND $2 AND c.desfecho IN ('Parto','Não informado')
  AND l.cidade='São Carlos' AND (cardinality($3::text[]) = 0 OR l.regiao=ANY($3))
GROUP BY 1 ORDER BY min(f.faixakey)
