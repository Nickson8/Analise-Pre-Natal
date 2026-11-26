# Dimensão Unidade: UBS/USF pelo nome e bairro do CNES completado pelo E-SUS

A Entrega 1 copia `tipoUnidade` do cadastro da unidade no E-SUS e o bairro da unidade do CNES. O profiling das unidades ([docs/profiling/unidades.md](../profiling/unidades.md)) mostrou dois problemas.

1. **O tipo cadastrado não separa UBS de USF.** No CNES e no PEC, as 35 unidades básicas que aparecem nos fatos são todas "Centro de Saúde/Unidade Básica" (tipo 02). Justamente a comparação que interessa ao gestor, o modelo tradicional contra a Saúde da Família, sumiria. O nome distingue as duas, e os tipos de equipe confirmam: as unidades "UBS" ativas têm equipes eAP e as "USF" têm eSF, sem exceção.
2. **O CNES corta o bairro em 20 caracteres** ("CONJUNTO HABITACIONA", "JARDIM CRUZEIRO DO S"). Isso acontece em 7 das 39 unidades. O E-SUS guarda o nome completo.

Decidimos:

- **`tipoUnidade`** = "UBS" ou "USF" pelo prefixo do nome da unidade no E-SUS. Para as demais, a descrição do tipo CNES.
- **`bairroUnidade`** = o bairro do CNES, a fonte de endereço do modelo. Ele é atualizado todo mês, enquanto o cadastro de unidades do E-SUS pode ficar para trás. **Exceção:** quando o bairro do CNES tem 20 caracteres (cortado) e o bairro do E-SUS, normalizado, começa com ele, vale o do E-SUS. Assim só se repõe o que o CNES cortou, sem trocar um bairro por outro.

## Opções consideradas

- **Tipo do CNES como está:** fiel à fonte, mas o atributo teria um valor só para 35 das 39 unidades.
- **UBS/USF pelo tipo de equipe da unidade** (eSF → USF, eAP → UBS): diz o mesmo que o nome, mas depende de haver equipe ativa (a UBS Faga, desativada, não tem nenhuma) e exige mais duas tabelas no Staging. Como o backup é congelado ([ADR 0001](0001-carga-unica-com-data-de-corte.md)), a fragilidade de uma regra por nome não pesa.
- **Endereço inteiro do E-SUS:** o cadastro do PEC tem CEP, rua, número e bairro completos e, nas unidades ativas, igual ao CNES. Foi descartado para manter o CNES como fonte do endereço, como no modelo da Entrega 1.
- **Bairro do CNES cortado como está:** a grafia final já depende do ticket de normalização de bairros, mas o valor exibido ficaria truncado, e o casamento com a Região Cidadã ficaria mais difícil.

## Consequências

- `tipoUnidade` passa de copiado a derivado, e `bairroUnidade` passa a usar as duas fontes (seções 1.4.4 e 1.7 do relatório; itens 23 e 24 de `docs/mudancas-no-relatorio-entrega-1.md`).
- Se um dia a carga deixar de ser única, a regra por nome precisa ser revista a cada carga.
