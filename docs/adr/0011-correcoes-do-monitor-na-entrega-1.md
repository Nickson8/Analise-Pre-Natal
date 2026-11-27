# Correções do monitor na Entrega 1: contador em FatoProcedimento, hierarquias completas e dimensão Faixa Etária

Na correção da Entrega 1, o monitor pediu três mudanças no modelo:

1. A tabela de fatos sem fato (seção 2.2) precisa de um atributo criado como medida numérica aditiva que vale sempre 1, para que as contagens usem SOMA e não COUNT.
2. As hierarquias das dimensões devem ser completadas com mais atributos (o exemplo dado foi cidade, estado e país em Localidade), e o mesmo vale para as outras dimensões que podem ser enriquecidas.
3. A faixa etária deve ser uma tabela de dimensão própria.

Decidimos:

- **FatoProcedimento ganha o fato `qtdProcedimentos`**, armazenado com valor 1 em toda linha. É aditivo, agregado por SOMA. `procPorGestacao` passa a ser SOMA(`qtdProcedimentos`) ÷ SOMA(`acompanhamento`). A tabela continua sendo, na essência, uma tabela de fatos sem fato: o único fato é esse contador artificial.
- **Hierarquias completadas:**
  - **Localidade Residencial:** `bairro` ≤ `regiao` ≤ `cidade` ≤ `estado` ≤ `pais`. Cidade, estado e país vêm de `co_localidade_endereco` da Residência da Gestação → `tb_localidade` → `tb_uf` → `tb_pais` do E-SUS (tabelas de referência, sem dado pessoal). Município nulo continua tratado como São Carlos. Para residência em outro município, `bairro` e `regiao` continuam "Outro município", mas cidade, estado e país passam a ser os reais. Os distritos de Água Vermelha (9269) e Santa Eudóxia (10020), que o PEC cadastra como municípios, contam como São Carlos: a região deles sai do CEP de distrito ([ADR 0010](0010-bairros-por-de-para-manual.md)) e a `cidade` é São Carlos. Assim, "Outro município" passa de 41 para 33 Gestações.
  - **Unidade:** `bairroUnidade` ≤ `regiaoUnidade` ≤ `cidadeUnidade` ≤ `estadoUnidade` ≤ `paisUnidade` (pelo `CO_MUNICIPIO_GESTOR` do CNES casado com `tb_localidade.co_ibge`) e uma segunda hierarquia `tipoUnidade` ≤ `nivelAtencao` ("Atenção primária" para UBS e USF, "Atenção especializada" para as demais).
  - **Escolaridade:** `escolaridade` ≤ `nivelEnsino` ≤ `educacao` ("Educação básica" para Fundamental e Médio, "Educação superior", "Nenhuma", "Não informado"), seguindo a divisão da LDB (art. 21).
  - **Tipo de Procedimento:** `descricao` ≤ `categoria` ≤ `grupo` ("Consulta de pré-natal", "Exame ou teste", "Saúde bucal"). Teste rápido e Exame laboratorial são o mesmo `grupo`.
  - **Data** não muda: já tem `dia` ≤ `mes` ≤ `bimestre` ≤ `quadrimestre` ≤ `ano`.
- **Nova dimensão Faixa Etária** (`faixaKey`), referenciada por FatoAcompanhamento, com um membro por idade de 10 a 55 anos mais o "Não informado" (chave 0) e a hierarquia `idade` ≤ `faixaQuinquenal` ≤ `faixaEtaria`. `faixaEtaria` mantém os valores da Entrega 1 ("Até 19 anos", "20 a 34 anos", "35 anos ou mais"). O membro de cada Gestação é escolhido pelo fato `idadeDesfecho`, que continua armazenado para MÉDIA, MÍNIMO e MÁXIMO.
- **`faixaEtaria` sai de Características da Gestação.** A bugiganga fica com `planejamento`, `risco`, `tipoGravidez` e `desfecho`: 3 × 3 × 4 × 4 = 144 linhas.

## Opções consideradas

- **Cidade da residência só pelo código do município, sem nome** ("São Carlos" ou "Outro município"): não exigiria nova extração, mas não forma uma hierarquia de verdade e não atende o pedido. As três tabelas de referência são pequenas e já foram conferidas no E-SUS (10057 → SÃO CARLOS / SÃO PAULO / BRASIL).
- **Faixa Etária só com as três faixas:** cumpre o pedido, mas não tem hierarquia. Com a idade e as faixas quinquenais, a dimensão permite drill-down das faixas da Nota para idades mais finas, que é o que o monitor pediu nas outras dimensões.
- **Faixa Etária também em FatoProcedimento**, como Localidade Residencial: não é pedido por nenhuma consulta da Entrega 1, então fica de fora.

## Consequências

- O relatório muda nas seções 1.3, 1.4, 1.5, 1.7, 2.1 a 2.3 e no texto das consultas 3 e 4 (itens 4 a 6 da estrutura em `docs/mudancas-no-relatorio-entrega-1.md`).
- A extração ganha três arquivos de referência (`tb_localidade`, `tb_uf`, `tb_pais`), e o dump do Staging precisa ser gerado de novo.
- Em Localidade Residencial, o membro "Outro município" de `bairro`/`regiao` aparece sob várias cidades. Por isso, as consultas agrupam pelo caminho completo da hierarquia (país, estado, cidade, região, bairro), e não por `regiao` sozinha. Pelo mesmo motivo, a hierarquia é estrita pelo caminho, não pelo nome: municípios homônimos de estados diferentes (há quatro São Carlos em `tb_localidade`) são membros distintos.
- Os nomes do E-SUS vêm em maiúsculas. O ETL os grava com só a primeira letra de cada palavra em maiúscula, deixando "da", "de", "do", "das", "dos" e "e" em minúsculas ("São Carlos", "São Paulo", "Brasil").
