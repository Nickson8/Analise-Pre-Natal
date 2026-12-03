WITH eventos AS (
  SELECT p.idgestacao, d.dia, t.categoria, p.qtdprocedimentos,
    min(d.dia) FILTER (WHERE t.grupo = 'Consulta de pré-natal')
      OVER (PARTITION BY p.idgestacao) AS primeira
  FROM dw.fato_procedimento p
  JOIN dw.dim_data d USING (datakey)
  JOIN dw.dim_tipo_procedimento t USING (prockey)
)
SELECT to_char(CASE $3::text
    WHEN 'ano' THEN date_trunc('year',dia)
    WHEN 'quadrimestre' THEN date_trunc('year',dia) + ((extract(month FROM dia)::int-1)/4)*interval '4 months'
    WHEN 'bimestre' THEN date_trunc('year',dia) + ((extract(month FROM dia)::int-1)/2)*interval '2 months'
    ELSE date_trunc('month',dia) END, 'YYYY-MM') AS "Início do período",
  coalesce(sum(qtdprocedimentos) FILTER (WHERE categoria = 'Consulta de pré-natal'),0)::int AS "Consultas",
  coalesce(sum(qtdprocedimentos) FILTER (WHERE categoria = 'Teste rápido'),0)::int AS "Testes rápidos",
  coalesce(sum(qtdprocedimentos) FILTER (WHERE categoria = 'Exame laboratorial'),0)::int AS "Exames laboratoriais",
  coalesce(sum(qtdprocedimentos) FILTER (WHERE categoria = 'Saúde bucal'),0)::int AS "Saúde bucal",
  sum(qtdprocedimentos)::int AS "Total de procedimentos",
  count(DISTINCT idgestacao) FILTER (WHERE dia = primeira AND categoria = 'Consulta de pré-natal')::int AS "Primeiras consultas"
FROM eventos WHERE extract(year FROM dia) >= 2022 AND extract(year FROM dia) BETWEEN $1 AND $2 GROUP BY 1 ORDER BY 1
