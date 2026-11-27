# Profiling: bairros e Região Cidadã (E-SUS, CNES e DNE)

Medido em 2026-11-26 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`) e no CNES 202609. Só agregados. Universo: a Residência da Gestação das 8.399 Gestações carregadas ([profiling de Gestação](gestacao.md), [profiling de Gestante](gestante.md)) e as 39 unidades dos Procedimentos ([profiling de unidades](unidades.md)).

## Resumo

- **O nome exato não basta.** Depois de normalizar (maiúsculas, sem acento, só letras e dígitos), as grafias do E-SUS casam com a lista da Região Cidadã em **51,6%** das 8.139 Gestações de São Carlos com bairro, e só 6 das 39 unidades casam. O que falta é quase todo apelido de um bairro da lista: "CIDADE ARACY" (1.424 Gestações) × "Loteamento de Interesse Social Cidade Aracy", "CONJUNTO HABITACIONAL DOM CONSTANTINO AMSTALDEN" × "Residencial Constantino Amstalden (São Carlos VIII)".
- **Método:** um de-para manual e versionado, [`data/referencia/bairros.csv`](../../data/referencia/bairros.csv), com 303 grafias (`grafia, bairro, regiao, evidencia`), lido pelo PySpark num lookup exato. Não há casamento aproximado em tempo de execução ([ADR 0010](../adr/0010-bairros-por-de-para-manual.md)).
- **Vocabulário:** o `bairro` canônico é a grafia do DNE (`tb_bairro`) quando ela existe. Sem ela, vale o nome da Região Cidadã e, sem nenhum dos dois, a grafia normalizada. As 290 grafias da Residência viram **190 bairros**.
- **Distritos pelo CEP:** 13578 = Água Vermelha (Região 8), 13579 = Santa Eudóxia (Região 9), seja qual for o bairro digitado. Nenhum outro bairro usa esses prefixos.
- **Cobertura final:** **94,8%** das Gestações de São Carlos com bairro ganham uma região (meta: 90%). Nas unidades, 37 de 39 têm região. As 2 sem região são UBS/USF.

## Cobertura

### Residência da Gestação

Base: 8.139 Gestações com Residência em São Carlos (município 10057, nulo ou um dos distritos 9269 e 10020) e bairro preenchido ([28](bairros/28-bairros-residencia-distribuicao.md)). A medição original (8.131) deixava de fora as 8 Gestações cujo cadastro aponta para os distritos como municípios; os números abaixo já as incluem (recalculado no Staging em 2026-11-27). As sem bairro ficam "Não informado", e as de outro município, "Outro município" ([profiling de Gestante](gestante.md)). Nenhuma das duas entra no casamento.

| Como a região foi atribuída | Gestações | % |
|---|---|---|
| Nome igual ao da Região Cidadã | 4.196 | 51,6 |
| Apelido evidente (prefixo, abreviação, numeração, erro de digitação) | 3.335 | 41,0 |
| CEP de distrito (13578, 13579) | 184 | 2,3 |
| **Não mapeado** | 424 | 5,2 |

| Região | Gestações |
|---|---|
| Região 1 | 634 |
| Região 2 | 642 |
| Região 3 | 1.062 |
| Região 4 | 584 |
| Região 5 | 631 |
| Região 6 | 1.321 |
| Região 7 | 2.645 |
| Região 8 (Água Vermelha) | 96 |
| Região 9 (Santa Eudóxia) | 100 |
| Não mapeado | 424 |

Os maiores "Não mapeado": Vila Izabel (187), Área rural de São Carlos (152), Residencial Santo Antônio (30), Loteamento Residencial Ipê-Mirim (23). Os demais têm até 3 Gestações cada.

### Unidades

| Como a região foi atribuída | Unidades |
|---|---|
| Nome igual | 6 |
| Apelido evidente (inclui os 5 bairros cortados em 20 caracteres) | 27 |
| DNE do CEP da unidade (UBS Redenção → Região 6, UBS Santa Paula → Região 2) | 2 |
| CEP de distrito (USF Água Vermelha, USF Santa Eudóxia) | 2 |
| **Não mapeado** (UBS Vila Isabel, USF CDHU) | 2 |

## Problemas dos dados e como lidamos com eles

| # | Problema | Volume | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **A lista da Região Cidadã é parcial e usa nomes oficiais longos**, enquanto o E-SUS usa o DNE e apelidos | 48,4% das Gestações sem nome igual | De-para manual com uma coluna de evidência; apelido só quando é evidente | Q1, Q5 |
| 2 | **Grafias duplicadas do mesmo bairro** ("JARDIM JOCKEI CLUB A", "JOCKEY CLUB", "JOQUEI CLUBE", "JARDIM JOCKEY CLUBE") | 290 grafias → 190 bairros | Todas viram o mesmo `bairro` canônico (DNE) | Q2, Q13-g |
| 3 | **Distritos com bairros internos** ("PORTAL DO VALE I/II" em Água Vermelha) e a unidade de Santa Eudóxia com bairro "CENTRO" no CNES | 177 Gestações; 2 unidades | Região pelo CEP antes do de-para: 13578 → Região 8, 13579 → Região 9. O `bairro` continua o informado | Q3 |
| 4 | **Área rural de São Carlos** (CEP 13577) não pertence a nenhuma região | 152 Gestações (1,9%) | `regiao` = "Não mapeado"; o bairro "ÁREA RURAL DE SÃO CARLOS" fica, para isolar o grupo | Q4 |
| 5 | **Bairros fora da lista** ou com par ambíguo | 424 Gestações (5,2%) | "Não mapeado". Não se usa inferência geográfica (mapa, vizinhança, área da UBS) | Q5 |
| 6 | **Vila Izabel**: o DNE a separa de Vila Elizabeth; a lista tem "Vila Santa Isabel" e "Vila Elizabeth" (Região 5). O CEP da UBS Vila Isabel cai em Vila Marcelino (Região 5), mas a USF CDHU tem bairro Vila Izabel e fica junto ao CDHU (Região 6) | 187 Gestações (2,3%), 2 unidades | "Não mapeado": as evidências se contradizem | Q10 |
| 7 | **O bairro da unidade vem cortado em 20 caracteres no CNES e também no E-SUS**: o PEC copia do CNES, então a exceção do ADR 0007 ("completa pelo E-SUS") nunca dispara | 7 unidades, 5 grafias | A grafia cortada é uma linha do de-para. Quando o prefixo é ambíguo ("CONJUNTO HABITACIONA", "JARDIM SANTA MARIA I"), vale o bairro do DNE para o CEP da unidade ([29](bairros/29-bairros-dne-do-cep-das-unidades.md)) | Q12, [ADR 0007](../adr/0007-dimensao-unidade-tipo-e-bairro.md) revisado |
| 8 | **Bairro da unidade sem par na lista** ("REDENCAO", "SANTA PAULA") | 2 unidades | Região do bairro do DNE para o CEP da unidade: Jardim Medeiros (Região 6) e Parque Arnold Schimidt (Região 2). O `bairroUnidade` fica com o nome do CNES | Q11 |
| 9 | **Pares perigosos** para casamento aproximado (Jardim Paulista R6 × Jardim Paulistano R2, Jardim Santa Maria R4 × Santa Maria II R1, Parque × Jardim Social Belvedere) | — | Cada grafia foi revisada à mão. Nomes que podem ser qualquer um dos dois ("SAO JOSE", "BELVEDERE", "MONTE CARLO") ficam "Não mapeado" | Q1, Q13 |

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

### `bairro` e `regiao` (Dimensão Localidade Residencial)

Continuação das regras 1 a 4 do [profiling de Gestante](gestante.md) (linha vigente, município, normalização, CEP):

1. **Grafia:** `no_bairro` da Residência normalizado: maiúsculas, sem acento, sequências que não são letras ou dígitos trocadas por um espaço, sem espaços nas pontas.
2. **Vazia** → `bairro` = `regiao` = "Não informado". **Outro município** → `bairro` = `regiao` = "Outro município".
3. **`bairro`** = coluna `bairro` de `data/referencia/bairros.csv` para a grafia.
4. **`regiao`:** CEP começando com 13578 → "Região 8"; com 13579 → "Região 9"; senão, a coluna `regiao` do de-para ("Região 1" a "Região 9" ou "Não mapeado").
5. **Grafia ausente do de-para:** `bairro` = a grafia normalizada, `regiao` = "Não mapeado" (ou a do CEP de distrito). A grafia é listada em `dw.conferencia`, sem falhar a carga.

### `bairroUnidade` e `regiaoUnidade` (Dimensão Unidade)

1. **Grafia:** `NO_BAIRRO` do CNES 202609, normalizado como acima.
2. **`bairroUnidade`** = coluna `bairro` do de-para (inclui os nomes cortados em 20 caracteres, já completados).
3. **`regiaoUnidade`:** mesma regra 4 da residência, usando `CO_CEP` do CNES.
4. Grafia ausente: como a regra 5 da residência.
5. Membro "Não informado" da Dimensão Unidade: `bairroUnidade` = `regiaoUnidade` = "Não informado".

## Para o ETL

- **Regra:** `data/referencia/bairros.csv`, lido direto pelo PySpark ([ADR 0008](../adr/0008-regras-no-pyspark-sobre-staging-bruto.md)). A coluna `evidencia` é documentação e não entra no DW.
- **Fonte:** `data/regiao-cidada/bairros.csv` (197 bairros, Relatórios Anuais da Ouvidoria de 2025 e 2024, coluna `relatorio`), carregado no esquema `regiao` do Staging por `staging-seed`. O ETL não precisa dele para atribuir a região, porque o de-para já a traz. Ele serve à conferência: toda região do de-para que não for "Não mapeado" tem que vir de um bairro dessa lista ou de um CEP de distrito.
- **DNE:** `tb_bairro` e `tb_logradouro` **não** entram no Staging. Foram usados só para montar o de-para, e o nome canônico já está no CSV.
- **Conferência** (`data/referencia/esperado.csv`): 94,8% das Gestações de São Carlos com bairro mapeadas; 424 "Não mapeado"; 37 de 39 unidades com região.
- **Manutenção:** uma nova grafia exige uma nova linha no de-para, com a evidência. Se a carga deixar de ser única ([ADR 0001](../adr/0001-carga-unica-com-data-de-corte.md)), as grafias listadas na conferência viram trabalho manual a cada carga.

## Consultas

- [28](bairros/28-bairros-residencia-distribuicao.md): grafias normalizadas da Residência da Gestação, faixa de CEP e nome no DNE (`sql/profiling/28-bairros-residencia-distribuicao.sql`).
- [29](bairros/29-bairros-dne-do-cep-das-unidades.md): bairro do PEC e bairro do DNE para o CEP das unidades com bairro cortado ou sem par (`sql/profiling/29-bairros-dne-do-cep-das-unidades.sql`).
- O de-para foi montado a partir de 28, das 39 unidades do [CNES](../../data/cnes/estabelecimentos-354890-202609.csv) e da [lista da Região Cidadã](../../data/regiao-cidada/bairros.csv). O casamento aproximado só ajudou a escrever o rascunho, e cada linha foi revisada.
