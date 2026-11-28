-- Esquema dw, recriado do zero a cada execução do dw-load (carga completa, ADR 0001).
-- Os nomes de atributo seguem o modelo (dataKey, nivelEnsino...) sem aspas, então o
-- Postgres os guarda em minúsculas e as consultas podem escrevê-los como no relatório.
DROP SCHEMA IF EXISTS dw CASCADE;
CREATE SCHEMA dw;
