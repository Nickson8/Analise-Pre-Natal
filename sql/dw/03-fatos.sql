-- Fatos (especificação do ETL, seção 6). Os fatos usam coalesce(chave, 0), então toda FK é NOT NULL.

-- 6.1 FatoAcompanhamento: uma linha por Gestação.
CREATE TABLE dw.fato_acompanhamento (
    dataKey            integer  NOT NULL REFERENCES dw.dim_data,
    escKey             integer  NOT NULL REFERENCES dw.dim_escolaridade,
    lugarKey           integer  NOT NULL REFERENCES dw.dim_localidade_residencial,
    unidadeKey         integer  NOT NULL REFERENCES dw.dim_unidade,
    caracterKey        integer  NOT NULL REFERENCES dw.dim_caracteristicas_gestacao,
    faixaKey           integer  NOT NULL REFERENCES dw.dim_faixa_etaria,
    idGestacao         bigint   PRIMARY KEY,                -- DD: co_unico_pre_natal da Gestação
    acompanhamento     smallint NOT NULL CHECK (acompanhamento = 1),
    qtdConsultas       integer  NOT NULL CHECK (qtdConsultas >= 0),
    igPrimeiraConsulta smallint,                            -- nula sem consulta
    idadeDesfecho      smallint CHECK (idadeDesfecho BETWEEN 10 AND 55),
    cumpreA            smallint NOT NULL CHECK (cumpreA IN (0, 1)),
    cumpreB            smallint NOT NULL CHECK (cumpreB IN (0, 1)),
    cumpreG            smallint NOT NULL CHECK (cumpreG IN (0, 1)),
    cumpreH            smallint NOT NULL CHECK (cumpreH IN (0, 1)),
    cumpreK            smallint NOT NULL CHECK (cumpreK IN (0, 1)),
    pontuacaoC3        smallint NOT NULL CHECK (pontuacaoC3 BETWEEN 0 AND 46)
);

CREATE INDEX ON dw.fato_acompanhamento (dataKey);
CREATE INDEX ON dw.fato_acompanhamento (escKey);
CREATE INDEX ON dw.fato_acompanhamento (lugarKey);
CREATE INDEX ON dw.fato_acompanhamento (unidadeKey);
CREATE INDEX ON dw.fato_acompanhamento (caracterKey);
CREATE INDEX ON dw.fato_acompanhamento (faixaKey);

-- 6.2 FatoProcedimento: uma linha por Procedimento. Sem chave primária: o grão não tem
-- chave natural única (as atividades em saúde bucal são uma por registro).
CREATE TABLE dw.fato_procedimento (
    dataKey              integer  NOT NULL REFERENCES dw.dim_data,
    procKey              integer  NOT NULL REFERENCES dw.dim_tipo_procedimento,
    unidadeKey           integer  NOT NULL REFERENCES dw.dim_unidade,
    lugarKey             integer  NOT NULL REFERENCES dw.dim_localidade_residencial,
    idGestacao           bigint   NOT NULL,                 -- DD
    trimestreGestacional smallint NOT NULL CHECK (trimestreGestacional IN (1, 2, 3)),  -- DD
    qtdProcedimentos     smallint NOT NULL CHECK (qtdProcedimentos = 1)  -- ADR 0011, agregado por SOMA
);

CREATE INDEX ON dw.fato_procedimento (dataKey);
CREATE INDEX ON dw.fato_procedimento (procKey);
CREATE INDEX ON dw.fato_procedimento (unidadeKey);
CREATE INDEX ON dw.fato_procedimento (lugarKey);
CREATE INDEX ON dw.fato_procedimento (idGestacao);
