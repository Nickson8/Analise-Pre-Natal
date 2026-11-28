-- Conferência (especificação do ETL, seção 7): uma linha por divergência de esperado.csv,
-- e uma por grafia de bairro ausente do de-para (metrica identifica o caso, detalhe a grafia).
CREATE TABLE dw.conferencia (
    id            integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    metrica       text        NOT NULL,
    esperado      numeric,
    obtido        numeric,
    diferenca     numeric,
    detalhe       text,
    registradoEm  timestamptz NOT NULL DEFAULT now()
);
