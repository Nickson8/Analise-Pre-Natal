# Profiling: Gestante (nascimento, escolaridade, residência)

Medido em 2026-11-15 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`). Só agregados. Universo: as 8.399 Gestações carregadas ([profiling de Gestação](gestacao.md)), com Data de referência a partir de 2022-01-01 ([ADR 0004](../adr/0004-periodo-de-analise-a-partir-de-2022.md)). A Gestante é o **cidadão ativo** do grupo de prontuários da Gestação ([ADR 0005](../adr/0005-identidade-da-gestacao.md)).

## Resumo

- **Data de nascimento:** `tb_cidadao.dt_nascimento` do cidadão ativo. Nunca é nula. Idades fora de 10 a 55 anos (3 Gestações) viram "Não informado".
- **Escolaridade:** o E-SUS tem **um código só**, de uma lista de 15 valores. O modelo passa a ter `escolaridade` (a lista) ≤ `nivelEnsino`, mais `modalidade`, e perde `concluido` ([ADR 0006](../adr/0006-dimensao-escolaridade-a-partir-da-lista-do-e-sus.md)). É nula em **46,6%** das Gestações. Fonte: valor atual do cidadão ativo, sem complementos.
- **Residência da Gestação:** a última linha de **`ta_cidadao`** (auditoria do cadastro) até a Data de referência, ou o `tb_cidadao` atual quando não há linha. Bairro, CEP e município saem da mesma linha. O endereço atual erraria o bairro em cerca de 1 a cada 5 Gestações.
- **Bairro:** 293 nomes distintos depois de normalizar, e 94,6% das Gestações de São Carlos casam com a lista do DNE no PEC (`tb_bairro`). O casamento com o CNES e a Região Cidadã fica para o ticket "Normalização de bairros entre fontes".

## Problemas dos dados e como lidamos com eles

| # | Problema | Volume | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **Nascimentos diferentes entre os cadastros unificados** da mesma Gestante | 72 Gestações (0,9%) | Vale o cidadão ativo, como os demais atributos | Q1 |
| 2 | **Idade implausível** na Data de referência | 3 Gestações > 55 anos, nenhuma < 10 | `idadeDesfecho` nula e `faixaEtaria` "Não informado" fora de 10 a 55 anos | Q1 |
| 3 | **Escolaridade é um código só.** Não existem nível, modalidade e conclusão separados. Conclusão só é conhecida no Fundamental | lista de 15 valores | `escolaridade` + `nivelEnsino` + `modalidade` por de-para; `concluido` sai | Q2, [ADR 0006](../adr/0006-dimensao-escolaridade-a-partir-da-lista-do-e-sus.md) |
| 4 | **Escolaridade de educação infantil** (Creche, Pré-escola, Classe Alfabetizada) | 8 Gestações | "Não informado" | Q3 |
| 5 | **Escolaridade nula** | 3.918 Gestações (46,6%) | "Não informado". Outros cidadãos do grupo completariam 1,4% e a ficha de cadastro individual até a Data de referência 3,0%; não compensam | Q4 |
| 6 | **Escolaridade na Data de referência × atual.** O histórico (`tl_cidadao`) parou em jan/2021 | — | Usa o valor atual (Data de corte). A escolaridade raramente diminui, e o atual é o mais preenchido | Q4 |
| 7 | **`tb_cidadao` só tem o endereço atual, e `tl_cidadao` parou em jan/2021.** A revisão "até a Data de referência" de `tl_cidadao` é sempre de 2015–2021 | revisões de 2015-07 a 2021-01 | Não usar `tl_cidadao`. A auditoria `ta_cidadao` guarda a linha inteira a cada inserção (I) ou alteração (U), de 2021 a 2026 | Q6 |
| 8 | **A Gestante muda de endereço.** Na linha de `ta_cidadao` vigente na Data de referência, o bairro difere do atual em 19,3% das Gestações e o CEP em 22,6%. Outras 4,3% tinham bairro na Data de referência e hoje estão sem | 8.054 Gestações (95,9%) têm linha de auditoria | **Residência = última linha I/U de `ta_cidadao` com `dt_auditoria` ≤ Data de referência** (desempate por `co_seq_tacidadao`); sem linha (4,1%), o `tb_cidadao` atual | Q6 |
| 9 | **Ficha domiciliar** (`tb_fat_cad_domiciliar`) quase não cobre as Gestantes | 456 Gestações (5,4%); completaria 26 bairros (0,3%) | Fora | Q7 |
| 10 | **Residência fora de São Carlos** | 40 Gestações (0,5%) na auditoria; 27 (0,3%) no atual. Pela regra da Residência (auditoria, senão atual), 41, das quais 8 nos distritos de Água Vermelha (9269) e Santa Eudóxia (10020), que o PEC cadastra como municípios: 33 de fato fora (medido no Staging em 2026-11-27) | `bairro` e `regiao` = "Outro município"; os distritos contam como São Carlos | Q8 |
| 11 | **Município nulo** | 208 (2,5%) na auditoria; 500 (6,0%) no atual, quase todas também sem bairro | Tratado como São Carlos. Sem bairro → "Não informado" | Q8 |
| 12 | **Bairro ou CEP nulos** (atual) | bairro 496 (5,9%), CEP 547 (6,5%) | "Não informado" | modelo (1.4.3), Q9 |
| 13 | **CEP**: nenhum preenchido fora do formato de 8 dígitos; 25 (0,3%) fora da faixa 13560-000 a 13579-999 | — | Só dígitos, da mesma linha do bairro, sem conferir com o bairro | Q9 |
| 14 | **Bairro sujo:** maiúsculas/minúsculas, acentos, abreviações, quase-duplicatas ("JARDIM JOCKEI CLUB A" × "JARDIM JOCKEY CLUBE"), distritos fora do DNE (Santa Eudóxia, Água Vermelha) | 501 grafias → 330 em maiúsculas → 293 normalizados; 96 com uma Gestação só; 392 Gestações de São Carlos (5,0%) sem nome igual em `tb_bairro` | Normalização do lado do E-SUS: maiúsculas, sem acento, só letras e dígitos separados por um espaço. O casamento entre fontes fica para o ticket "Normalização de bairros entre fontes" | Q10 |

Os números das linhas 8 a 11 vêm de [26](gestante/26-gestante-endereco-auditoria.md). As linhas 7 e 12 vêm de [22](gestante/22-gestante-endereco.md) e [25](gestante/25-gestante-endereco-historico.md) (em 22, as linhas 09 e 10 usam `tl_cidadao` e ficaram obsoletas depois de 25), a 14 de [23](gestante/23-gestante-bairro-sujeira.md) e de [bairros.md](gestante/bairros.md), e as demais de [20](gestante/20-gestante-nascimento-escolaridade.md) e [21](gestante/21-gestante-escolaridade-distribuicao.md).

## Distribuição

**Idade na Data de referência** ([20](gestante/20-gestante-nascimento-escolaridade.md)): 10 a 19 anos 904 (10,8%), 20 a 34 anos 6.052 (72,1%), 35 a 55 anos 1.440 (17,1%), > 55 anos 3.

**Escolaridade** ([21](gestante/21-gestante-escolaridade-distribuicao.md)): Médio 30,7%, Fundamental 5ª a 8ª 8,1%, Fundamental completo 3,9%, Superior 3,8%, Médio Especial 3,5%, Fundamental 1ª a 4ª 1,0%, EJA (Fundamental e Médio) 1,7%, Nenhum 0,2%, nula 46,6%. O volume de "Ensino Médio Especial" (297) parece alto para educação especial e pode ser erro de digitação no cadastro. Fica como está.

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

### Gestante

A Gestante é o cidadão ativo (`tb_cidadao.st_ativo = 1`) do grupo de prontuários da Gestação, o mesmo da cópia de `tb_pre_natal` que fornece os atributos ([ADR 0005](../adr/0005-identidade-da-gestacao.md)).

### `idadeDesfecho` e `faixaEtaria`

- `idadeDesfecho` = anos completos entre `tb_cidadao.dt_nascimento` e a Data de referência. Se ficar fora de 10 a 55, é nula.
- `faixaEtaria`: até 19, 20 a 34, 35 ou mais; "Não informado" quando `idadeDesfecho` é nula.

### Dimensão Escolaridade

Fonte: `tb_cidadao.co_escolaridade` atual do cidadão ativo → `tb_escolaridade.no_escolaridade`. Nulo → "Não informado" nos três atributos.

| `co_escolaridade` | `escolaridade` (descrição do E-SUS) | `nivelEnsino` | `modalidade` |
|---|---|---|---|
| 1, 2, 3 | Creche; Pré-escola; Classe Alfabetizada | Não informado | Não informado |
| 4 | Ensino Fundamental 1ª a 4ª séries | Fundamental | Regular |
| 5 | Ensino Fundamental 5ª a 8ª séries | Fundamental | Regular |
| 6 | Ensino Fundamental Completo | Fundamental | Regular |
| 7 | Ensino Fundamental Especial | Fundamental | Especial |
| 8 | Ensino Fundamental EJA - séries iniciais | Fundamental | EJA |
| 9 | Ensino Fundamental EJA - séries finais | Fundamental | EJA |
| 10 | Ensino Médio, Médio 2º Ciclo (Científico, Técnico e etc) | Médio | Regular |
| 11 | Ensino Médio Especial | Médio | Especial |
| 12 | Ensino Médio EJA (Supletivo) | Médio | EJA |
| 13 | Superior, Aperfeiçoamento, Especialização, Mestrado, Doutorado | Superior | Regular |
| 14 | Alfabetização para Adultos (Mobral, etc) | Fundamental | EJA |
| 15 | Nenhum | Nenhum | Não se aplica |
| nulo | Não informado | Não informado | Não informado |

Para os códigos 1 a 3, `escolaridade` também vira "Não informado". O código 14 não aparece nas Gestações carregadas.

### Dimensão Localidade Residencial

1. **Linha vigente:** a última linha de `ta_cidadao` do cidadão ativo com `co_tipo_auditoria` em ('I', 'U') e `dt_auditoria::date` ≤ Data de referência, com desempate pelo maior `co_seq_tacidadao`. Sem essa linha, `tb_cidadao`. `no_bairro`, `ds_cep` e `co_localidade_endereco` saem da mesma linha.
2. **Município:** `co_localidade_endereco` não nulo e fora de 10057 (São Carlos), 9269 e 10020 (distritos de Água Vermelha e Santa Eudóxia) → `bairro` = `regiao` = "Outro município". Nulo → tratado como São Carlos.
3. **`bairro`:** `no_bairro` normalizado (maiúsculas, sem acento, sequências de caracteres que não são letras ou dígitos trocadas por um espaço, sem espaços nas pontas). Vazio → "Não informado" (e `regiao` "Não informado"). A grafia final e a `regiao` seguem as regras do [profiling de bairros](bairros.md).
4. **`cep`:** só os dígitos de `ds_cep`; vazio → "Não informado".

## Para o ETL

- O Staging precisa de `ta_cidadao` (1,6 GB e 1,5 milhão de linhas no total) só para os cidadãos ativos das Gestantes e só com as colunas de endereço, a data e o tipo da auditoria. O join com `tb_revisao` (7 milhões de linhas) não é necessário.
- A data de nascimento e a escolaridade vêm do `tb_cidadao` atual.
