WITH quadrimestres AS (
  SELECT DISTINCT ano, quadrimestre
  FROM dw.dim_data
  WHERE ano BETWEEN $1 AND $2
), desempenho AS (
  SELECT d.ano, d.quadrimestre,
         round(avg(a.pontuacaoc3), 2)::float AS media,
         sum(a.acompanhamento)::int AS gestacoes
  FROM dw.fato_acompanhamento a
  JOIN dw.dim_data d USING (datakey)
  JOIN dw.dim_caracteristicas_gestacao c USING (caracterkey)
  JOIN dw.dim_localidade_residencial l USING (lugarkey)
  WHERE d.ano BETWEEN $1 AND $2
    AND l.cidade = 'São Carlos'
    AND c.desfecho IN ('Parto', 'Não informado')
  GROUP BY d.ano, d.quadrimestre
)
SELECT format('%s · %sº quadrimestre', q.ano, q.quadrimestre) AS "Período",
       d.media AS "Pontuação média",
       coalesce(d.gestacoes, 0) AS "Gestações"
FROM quadrimestres q
LEFT JOIN desempenho d USING (ano, quadrimestre)
ORDER BY q.ano, q.quadrimestre
