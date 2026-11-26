# Regras de negócio no PySpark, sobre um Staging bruto

O profiling já escreveu as regras do DW em SQL contra o E-SUS: o universo e a fusão de Gestações (`sql/profiling/08-gestacao-universo.sql`), as janelas, o filtro de CBO e de participação, a deduplicação diária e a conversão AB→SIGTAP. Uma opção seria extrair já com essas regras aplicadas e deixar para o Spark só a montagem das dimensões. Decidimos o contrário. A extração copia para o Staging um **superconjunto bruto**:
- os pré-natais com DUM ou Desfecho a partir de cerca de 2021-01-01;
- os cidadãos dessas Gestantes;
- os registros de fato dessas pessoas a partir da mesma data;

sempre só com as colunas necessárias. **Todas** as regras rodam no PySpark.

As regras ficam num lugar só, no PySpark, onde a disciplina espera ver a transformação. Mudar uma regra não exige uma nova extração na VM, a que só um integrante tem acesso ([ADR 0002](0002-staging-local-entre-esus-e-etl.md)), e o Staging não precisa ser refeito.

## Consequências

- Os SQL de `sql/profiling/` não são reaproveitados pelo ETL. Eles servem de oráculo: o `dw-load` compara o DW com os números do profiling (Gestações, proporções de A/B/G/H/K, distribuição do `desfecho`). Uma divergência não faz a carga falhar: ela é avisada e gravada na tabela `conferencia` do DW, para ser checada.
- O filtro da extração precisa ser mais largo que o Período de análise ([ADR 0004](0004-periodo-de-analise-a-partir-de-2022.md)): o corte exato pela Data de referência é feito no Spark.
