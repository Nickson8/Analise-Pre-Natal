WITH resultado AS (
-- SQL_CONSULTA_6
)
SELECT format('%s · %sº quadrimestre', ano, quadrimestre) AS "Período",
       media_c3::float AS "Pontuação média", gestacoes::int AS "Gestações",
       prop_a::float AS "A (%)", prop_b::float AS "B (%)", prop_g::float AS "G (%)",
       prop_h::float AS "H (%)", prop_k::float AS "K (%)"
FROM resultado
WHERE ano * 10 + quadrimestre BETWEEN $1 AND $2
ORDER BY ano, quadrimestre
