-- Para um DW carregado antes da inclusão dos novos atributos da dimensão Data.
BEGIN;
ALTER TABLE dw.dim_data
    ADD COLUMN IF NOT EXISTS dataCompleta text,
    ADD COLUMN IF NOT EXISTS trimestre smallint CHECK (trimestre BETWEEN 1 AND 4),
    ADD COLUMN IF NOT EXISTS semestre smallint CHECK (semestre BETWEEN 1 AND 2);

UPDATE dw.dim_data
SET dataCompleta = to_char(dia, 'DD/MM/YYYY'),
    trimestre = extract(quarter FROM dia),
    semestre = CASE WHEN mes <= 6 THEN 1 ELSE 2 END
WHERE dataCompleta IS NULL OR trimestre IS NULL OR semestre IS NULL;

ALTER TABLE dw.dim_data
    ALTER COLUMN dataCompleta SET NOT NULL,
    ALTER COLUMN trimestre SET NOT NULL,
    ALTER COLUMN semestre SET NOT NULL;
COMMIT;
