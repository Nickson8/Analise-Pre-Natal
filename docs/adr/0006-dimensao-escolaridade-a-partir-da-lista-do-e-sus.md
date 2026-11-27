# Dimensão Escolaridade: a lista do E-SUS, agrupada em nível e modalidade, sem `concluido`

A Entrega 1 modelava a Dimensão Escolaridade com três atributos copiados ou derivados do cadastro do cidadão: `nivelEnsino`, `modalidade` e `concluido`. O profiling mostrou que o E-SUS não tem esses campos. Ele guarda **um único código** (`tb_cidadao.co_escolaridade` → `tb_escolaridade`), de uma lista de 15 valores que mistura nível, modalidade e, às vezes, conclusão: "Ensino Fundamental 5ª a 8ª séries", "Ensino Fundamental Completo", "Ensino Médio EJA (Supletivo)", "Superior, Aperfeiçoamento, Especialização, Mestrado, Doutorado"…

Só dá para saber se o nível foi concluído no Ensino Fundamental. "Ensino Médio" e "Superior" não dizem se a gestante terminou o curso. Decidimos:

- **`escolaridade`**: a descrição original do E-SUS (os 15 valores) mais "Não informado". É o atributo de menor nível e guarda tudo o que a fonte tem.
- **`nivelEnsino`**: Nenhum, Fundamental, Médio, Superior ou Não informado, derivado de `escolaridade` por uma tabela de-para fixa. Forma a hierarquia `escolaridade` ≤ `nivelEnsino`.
- **`modalidade`**: Regular, Especial, EJA, Não se aplica (para "Nenhum") ou Não informado, pela mesma tabela de-para.
- **`concluido` sai do modelo.**
- Creche, Pré-escola e Classe Alfabetizada (8 Gestações a partir de 2022) são erro de cadastro para uma gestante e viram "Não informado" nos três atributos.

A tabela de-para está em `docs/profiling/gestante.md`.

## Opções consideradas

- **Manter os três atributos:** `concluido` seria "Não informado" para Médio, Superior e EJA, ou seja, para a maioria das gestantes com escolaridade preenchida. O atributo existiria, mas não serviria para nenhuma análise.
- **Só os 15 valores originais:** perde o agrupamento por nível, que é o que a consulta 4 da Entrega 1 (escolaridade × planejamento) usa.

## Consequências

- O modelo muda nas seções 1.4.2, 1.7, nas figuras e na lista de atributos (item 3 de `docs/mudancas-no-relatorio-entrega-1.md`).
- A escolaridade é nula em 46,6% das Gestações carregadas. O DW usa só o valor atual do cidadão ativo, sem completar com outras fontes, porque isso ganharia cerca de 4 pontos percentuais com duas junções a mais no ETL. Essa ausência é uma limitação declarada da análise P3.

## Revisão

2026-11-27: o [ADR 0011](0011-correcoes-do-monitor-na-entrega-1.md) acrescenta o nível `educacao` acima de `nivelEnsino` (`escolaridade` ≤ `nivelEnsino` ≤ `educacao`).
