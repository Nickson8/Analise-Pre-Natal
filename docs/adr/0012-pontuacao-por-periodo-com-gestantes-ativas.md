# Pontuação por período: gestantes e puérperas ativas, como na Nota C3

A Nota C3 (item 4.1) põe no denominador as gestantes e as puérperas **ativas** no período avaliado. A consulta 6 (Desempenho Gestacional por quadrimestre) contava só as Gestações terminadas, no quadrimestre da Data de referência. Ela media o resultado final do pré-natal, e não o acompanhamento de cada período.

Decidimos que a consulta 6, em `sql/consultas/consulta6_desempenho.sql` e em `interface/sql/desempenho.sql`, passa a funcionar assim:

- **Quem conta:** a Gestação conta em todo quadrimestre em que esteve ativa em pelo menos um dia. Ela está ativa do primeiro Procedimento até a Data de referência + 42 dias, que é o fim do puerpério. Gestações em curso contam.
- **Pontos:** só os obtidos até o último dia do quadrimestre ou até a Data de corte, o que vier primeiro. As práticas são recalculadas a partir de FatoProcedimento. A prática A usa `cumpreA` e a data da primeira Consulta de pré-natal.
- **Ano:** é recalculado do mesmo jeito, com o ano como período. A mesma Gestação aparece em vários quadrimestres, então a quantidade é **semiaditiva** e não pode ser somada ao longo da dimensão Data.

As consultas 1, 3, 4 e 5 não mudam: medem o pré-natal completo e continuam só com `desfecho` "Parto" ou "Não informado" ([ADR 0003](0003-regras-das-boas-praticas-e-desvios-da-nota-c3.md)).

## Opções consideradas

- **Só tirar o filtro de "Em curso":** as 839 Gestações em curso têm Data de referência entre 13/05/2026 e 28/01/2027 e cairiam em períodos futuros. Os quadrimestres antigos também ficariam sem as Gestações que estavam em curso neles.
- **Manter só as terminadas:** é mais fácil de explicar, mas fica longe da Nota.

## Desvios que continuam

- **Entrada pelo primeiro Procedimento:** a DUM não está no DW. 10 Gestações sem aborto não têm nenhum Procedimento; elas entram pela Data de referência, se ela não passar da Data de corte.
- **Aborto fora de todos os períodos:** a Nota conta a gestante até o aborto. O DW não guarda a data do aborto em todos os casos.
- **Fotografia por quadrimestre:** a Nota acompanha mês a mês e não explica nesse documento como juntar os meses.
- **Só 46 dos 100 pontos, sem vínculo com equipe:** continua valendo o ADR 0003. A pontuação não é comparável à oficial.

## Consequências

- O 1º quadrimestre de 2022 não tem as puérperas cuja Gestação terminou em 2021, que estão fora do DW ([ADR 0004](0004-periodo-de-analise-a-partir-de-2022.md)).
- O 2º quadrimestre de 2026 só vai até a Data de corte e fica fora do gráfico.
- As notas caem, porque entram Gestações ainda incompletas: no 3º quadrimestre de 2025, a média passa de 34,14 (443 Gestações terminadas) para 28,42 (1.435 ativas).
- Sem o corte por período, o recálculo de A, B, G, H e K é igual a `cumpreA` a `cumpreK` nas 8.399 Gestações.
