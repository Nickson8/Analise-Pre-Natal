# Dimensão Unidade: UBS/USF pelo nome e bairro do CNES completado pelo de-para de bairros

A Entrega 1 copia `tipoUnidade` do cadastro da unidade no E-SUS e o bairro da unidade do CNES. O profiling das unidades ([docs/profiling/unidades.md](../profiling/unidades.md)) mostrou dois problemas.

1. **O tipo cadastrado não separa UBS de USF.** No CNES e no PEC, as 35 unidades básicas que aparecem nos fatos são todas "Centro de Saúde/Unidade Básica" (tipo 02). Justamente a comparação que interessa ao gestor, o modelo tradicional contra a Saúde da Família, sumiria. O nome distingue as duas, e os tipos de equipe confirmam: as unidades "UBS" ativas têm equipes eAP e as "USF" têm eSF, sem exceção.
2. **O CNES corta o bairro em 20 caracteres** ("CONJUNTO HABITACIONA", "JARDIM CRUZEIRO DO S"). Isso acontece em 7 das 39 unidades.

Decidimos:

- **`tipoUnidade`** = "UBS" ou "USF" pelo prefixo do nome da unidade no E-SUS. Para as demais, a descrição do tipo CNES.
- **`bairroUnidade`** = o bairro do CNES, a fonte de endereço do modelo. Ele é atualizado todo mês, enquanto o cadastro de unidades do E-SUS pode ficar para trás. O nome cortado é completado pelo de-para de bairros ([ADR 0010](0010-bairros-por-de-para-manual.md)): por prefixo único, ou, se o prefixo for ambíguo, pelo bairro do DNE para o CEP da unidade.

**Revisado em 2026-11-26** (ticket "Normalização de bairros entre fontes"): a primeira versão completava o nome pelo bairro do E-SUS (`tb_unidade_saude.no_bairro`). O PEC copia o bairro do CNES e guarda os mesmos 20 caracteres, então essa exceção nunca disparava ([consulta 29](../profiling/bairros/29-bairros-dne-do-cep-das-unidades.md)).

## Opções consideradas

- **Tipo do CNES como está:** fiel à fonte, mas o atributo teria um valor só para 35 das 39 unidades.
- **UBS/USF pelo tipo de equipe da unidade** (eSF → USF, eAP → UBS): diz o mesmo que o nome, mas depende de haver equipe ativa (a UBS Faga, desativada, não tem nenhuma) e exige mais duas tabelas no Staging. Como o backup é congelado ([ADR 0001](0001-carga-unica-com-data-de-corte.md)), a fragilidade de uma regra por nome não pesa.
- **Endereço inteiro do E-SUS:** o cadastro do PEC tem CEP, rua, número e bairro completos e, nas unidades ativas, igual ao CNES. Foi descartado para manter o CNES como fonte do endereço, como no modelo da Entrega 1.
- **Bairro do CNES cortado como está:** a grafia final já depende do ticket de normalização de bairros, mas o valor exibido ficaria truncado, e o casamento com a Região Cidadã ficaria mais difícil.

## Consequências

- `tipoUnidade` passa de copiado a derivado, e `bairroUnidade` passa a ser o bairro do CNES completado pelo de-para (seções 1.4.4 e 1.7 do relatório; itens 23 e 24 de `docs/mudancas-no-relatorio-entrega-1.md`).
- Se um dia a carga deixar de ser única, a regra por nome precisa ser revista a cada carga.

## Revisão (ADR 0011)

2026-11-27: o [ADR 0011](0011-correcoes-do-monitor-na-entrega-1.md) acrescenta `nivelAtencao` acima de `tipoUnidade` e `cidadeUnidade` ≤ `estadoUnidade` ≤ `paisUnidade` acima de `regiaoUnidade`.
