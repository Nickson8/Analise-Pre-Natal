SELECT l.regiao AS "Região", CASE WHEN $3 = 'bairro' THEN l.bairro END AS "Bairro",
  sum(a.acompanhamento)::int AS "Gestações",
  count(*) FILTER (WHERE c.risco = 'Alto risco')::int AS "Gestações de alto risco",
  round(100.0 * count(*) FILTER (WHERE c.risco = 'Alto risco')
    / nullif(count(*) FILTER (WHERE c.risco <> 'Não informado'),0),1)::float AS "Alto risco (%)"
FROM dw.fato_acompanhamento a
JOIN dw.dim_data d USING (datakey)
JOIN dw.dim_localidade_residencial l USING (lugarkey)
JOIN dw.dim_caracteristicas_gestacao c USING (caracterkey)
WHERE d.ano BETWEEN $1 AND $2 AND l.cidade = 'São Carlos'
GROUP BY 1,2 ORDER BY 1,2
