-- Dimensões (especificação do ETL, seção 5). O membro "Não informado" tem chave 0,
-- exceto em Data, Características da Gestação e Tipo de Procedimento.

-- 5.1 Data. Hierarquias: dia ≤ mes ≤ trimestre ≤ semestre ≤ ano e dia ≤ mes ≤ bimestre ≤ quadrimestre ≤ ano; diaSemana descritivo.
CREATE TABLE dw.dim_data (
    dataKey      integer  PRIMARY KEY,
    dia          date     NOT NULL UNIQUE,
    dataCompleta text     NOT NULL,
    mes          smallint NOT NULL CHECK (mes BETWEEN 1 AND 12),
    bimestre     smallint NOT NULL CHECK (bimestre BETWEEN 1 AND 6),
    trimestre    smallint NOT NULL CHECK (trimestre BETWEEN 1 AND 4),
    quadrimestre smallint NOT NULL CHECK (quadrimestre BETWEEN 1 AND 3),
    semestre     smallint NOT NULL CHECK (semestre BETWEEN 1 AND 2),
    ano          smallint NOT NULL,
    diaSemana    text     NOT NULL
);

-- 5.2 Escolaridade. Hierarquia: escolaridade ≤ nivelEnsino ≤ educacao; modalidade descritivo.
CREATE TABLE dw.dim_escolaridade (
    escKey       integer PRIMARY KEY,
    escolaridade text    NOT NULL,
    nivelEnsino  text    NOT NULL,
    educacao     text    NOT NULL,
    modalidade   text    NOT NULL
);

-- 5.3 Localidade Residencial. Hierarquia: bairro ≤ regiao ≤ cidade ≤ estado ≤ pais; cep descritivo.
CREATE TABLE dw.dim_localidade_residencial (
    lugarKey integer PRIMARY KEY,
    cep      text    NOT NULL,
    bairro   text    NOT NULL,
    regiao   text    NOT NULL,
    cidade   text    NOT NULL,
    estado   text    NOT NULL,
    pais     text    NOT NULL,
    UNIQUE (pais, estado, cidade, regiao, bairro, cep)
);

-- 5.4 Unidade. Hierarquias: bairroUnidade ≤ regiaoUnidade ≤ cidadeUnidade ≤ estadoUnidade ≤ paisUnidade;
-- tipoUnidade ≤ nivelAtencao.
CREATE TABLE dw.dim_unidade (
    unidadeKey    integer PRIMARY KEY,
    codigoCNES    text    NOT NULL UNIQUE,
    nome          text    NOT NULL,
    tipoUnidade   text    NOT NULL,
    nivelAtencao  text    NOT NULL,
    cepUnidade    text    NOT NULL,
    ruaUnidade    text    NOT NULL,
    numeroUnidade text    NOT NULL,
    bairroUnidade text    NOT NULL,
    regiaoUnidade text    NOT NULL,
    cidadeUnidade text    NOT NULL,
    estadoUnidade text    NOT NULL,
    paisUnidade   text    NOT NULL
);

-- 5.5 Características da Gestação (bugiganga): 3 × 3 × 4 × 4 = 144 linhas.
CREATE TABLE dw.dim_caracteristicas_gestacao (
    caracterKey  integer PRIMARY KEY,
    planejamento text    NOT NULL,
    risco        text    NOT NULL,
    tipoGravidez text    NOT NULL,
    desfecho     text    NOT NULL,
    UNIQUE (planejamento, risco, tipoGravidez, desfecho)
);

-- 5.6 Tipo de Procedimento: 23 membros. Hierarquia: descricao ≤ categoria ≤ grupo;
-- codigo, agravo e boaPratica descritivos.
CREATE TABLE dw.dim_tipo_procedimento (
    procKey    integer PRIMARY KEY,
    codigo     text    NOT NULL,
    descricao  text    NOT NULL,
    categoria  text    NOT NULL,
    grupo      text    NOT NULL,
    agravo     text    NOT NULL,
    boaPratica text    NOT NULL,
    UNIQUE (grupo, categoria, codigo)
);

-- 5.7 Faixa Etária: idades de 10 a 55 mais o membro 0 (47 linhas).
-- Hierarquia: idade ≤ faixaQuinquenal ≤ faixaEtaria.
CREATE TABLE dw.dim_faixa_etaria (
    faixaKey        integer PRIMARY KEY,
    idade           text    NOT NULL UNIQUE,
    faixaQuinquenal text    NOT NULL,
    faixaEtaria     text    NOT NULL
);
