SELECT l.regiao AS "Região", e.nivelensino AS "Escolaridade", f.faixaetaria AS "Faixa etária",
  round(100.0*count(*) FILTER (WHERE c.planejamento='Não')/count(*),1)::float AS "Não planejadas (%)"
FROM dw.fato_acompanhamento a
JOIN dw.dim_data d USING (datakey)
JOIN dw.dim_caracteristicas_gestacao c USING (caracterkey)
JOIN dw.dim_localidade_residencial l USING (lugarkey)
JOIN dw.dim_faixa_etaria f USING (faixakey)
JOIN dw.dim_escolaridade e USING (esckey)
WHERE d.ano BETWEEN $1 AND $2 AND c.planejamento IN ('Sim','Não') AND c.desfecho IN ('Parto','Não informado') AND l.regiao LIKE 'Região %' AND f.faixaetaria <> 'Não informado'
GROUP BY 1,2,3 ORDER BY 1,2,3
