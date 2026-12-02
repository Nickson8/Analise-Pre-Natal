# Carga única parametrizada pela Data de corte

O E-SUS a que temos acesso é um backup de maio de 2026 (Data de corte 2026-05-12, PEC 5.4.36; ver `docs/profiling/catalogo.md`), não a base viva descrita na Entrega 1 ("atualizada em tempo real"). Por isso o ETL faz uma carga completa única, e todo "hoje" do DW (Gestação em curso, Data de referência, quadrimestre corrente) é calculado em relação a uma Data de corte fixa, medida no próprio backup. Não há carga incremental. A frase da Entrega 1 de que a linha da gestação "é recalculada a cada carga" vira: recalcular é rodar de novo a carga completa.

## Consequências

- Gestações com DUM próxima da Data de corte ficam truncadas: por exemplo, a boa prática H vale 0 porque o 3º trimestre ainda não chegou, não por falha. As análises precisam separar essas gestações das encerradas: elas recebem `desfecho` = "Em curso" e ficam fora das análises padrão (ADR 0003). A exceção é a pontuação por período ([ADR 0012](0012-pontuacao-por-periodo-com-gestantes-ativas.md)).
- O quadrimestre que contém a Data de corte fica incompleto: o de maio a agosto de 2026 tem só 12 dias de dados.
