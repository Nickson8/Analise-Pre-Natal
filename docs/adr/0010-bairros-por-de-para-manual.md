# Bairros e Região Cidadã por de-para manual, com o DNE como vocabulário e o CEP para os distritos

A Entrega 1 deriva `regiao` e `regiaoUnidade` da lista de bairros por região do Relatório Anual da Ouvidoria. As fontes não falam a mesma língua. O E-SUS usa os nomes do DNE (Correios) e apelidos digitados à mão ("CIDADE ARACY", "JOQUEI CLUBE"). O CNES abrevia e corta em 20 caracteres ("JD DNA FRANCISCA", "CONJUNTO HABITACIONA"). A lista da Região Cidadã é parcial e usa nomes oficiais longos ("Loteamento de Interesse Social Cidade Aracy"). Pelo nome exato, depois de normalizar, só 51,6% das Gestações e 6 das 39 unidades ganham uma região ([profiling](../profiling/bairros.md)).

Decidimos:

- **Um de-para manual e versionado**, `data/referencia/bairros.csv` (`grafia, bairro, regiao, evidencia`), aplicado pelo PySpark num lookup exato sobre a grafia normalizada. A região só é atribuída com evidência documental: nome igual, apelido evidente ou o bairro do DNE para o CEP de uma unidade. O resto fica "Não mapeado".
- **O `bairro` canônico é o do DNE** (`tb_bairro`) quando existe. Sem ele, vale o nome da Região Cidadã e, por último, a grafia normalizada. As grafias duplicadas se fundem.
- **Os distritos vão pelo CEP antes do nome:** 13578 → Região 8 (Água Vermelha), 13579 → Região 9 (Santa Eudóxia), na residência e na unidade.
- A residência e a unidade usam **o mesmo de-para**, então `bairro` e `bairroUnidade` podem ser comparados.

Com isso, 94,8% das Gestações de São Carlos com bairro e 37 de 39 unidades ganham uma região.

## Opções consideradas

- **Casamento aproximado no ETL** (distância de edição, tokens): cobre mais sem trabalho manual, mas erra justamente nos pares parecidos de regiões diferentes (Jardim Paulista R6 × Jardim Paulistano R2, Jardim Santa Maria R4 × Jardim Santa Maria II R1), e um erro desses passa sem ninguém ver. Ele foi usado só para montar o rascunho.
- **Inferência geográfica** (mapa, vizinhança, área de abrangência da UBS): colocaria Vila Izabel (2,3% das Gestações) numa região, mas sem fonte que a sustente, e o profiling achou evidências contraditórias.
- **A grafia do E-SUS como `bairro`, sem unificar:** mais simples, mas o mesmo bairro apareceria como quatro valores.
- **O nome da Região Cidadã como canônico:** a lista é parcial (cerca de 197 bairros), e os bairros fora dela ficariam sem padrão.

## Consequências

- `regiao`, `bairro`, `bairroUnidade` e `regiaoUnidade` passam a depender de um CSV mantido à mão. Uma grafia nova cai em "Não mapeado" e aparece na conferência ([ADR 0008](0008-regras-no-pyspark-sobre-staging-bruto.md)). Com a carga única ([ADR 0001](0001-carga-unica-com-data-de-corte.md)), isso é trabalho de uma vez só.
- Cerca de 5% das Gestações ficam com região "Não mapeado", com destaque para Vila Izabel e a área rural. Isso entra nas limitações do relatório.
- O DNE do PEC (`tb_bairro`, `tb_logradouro`) não precisa entrar no Staging, porque o nome canônico já está no CSV.
- A regra do [ADR 0007](0007-dimensao-unidade-tipo-e-bairro.md) para os bairros cortados das unidades é substituída por linhas deste de-para.
