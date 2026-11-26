# Staging pseudonimizado por construção e distribuído por dump

Os colegas trabalham sobre cópias do Staging ([ADR 0002](0002-staging-local-entre-esus-e-etl.md)), então o Staging sai da VM e circula entre os integrantes. Decidimos que a extração **nunca** traz identificadores diretos: nome, CPF, CNS, telefone, e-mail, logradouro, número e CEP. O DW só usa bairro e município. Ficam os ids internos do PEC sem hash, que fora do PEC já são pseudônimos, e a data de nascimento completa, necessária para a idade no Desfecho. O bloqueio de colunas por nome do `esus-query` vale também para a extração, como rede de segurança, e o SQL de extração lista as colunas explicitamente, nunca usa `*`.

Assim, o Staging fica pseudonimizado sem uma etapa de pseudonimização à parte. Ele é distribuído como um `pg_dump -Fc` do banco `staging`, numa pasta privada do grupo no Google Drive, nunca pelo git, e é restaurado por `staging-restore`. O DW não é distribuído: cada integrante o gera localmente a partir do Staging, e a geração é determinística.

## Opções consideradas

- **Extrair tudo e pseudonimizar depois** (hash de ids, remoção de colunas): é uma etapa a mais que pode ser esquecida e deixa dados pessoais no Staging de quem extraiu.
- **Parquet em vez de dump do Postgres:** exigiria outra camada de leitura, sem ganho, porque o Staging já é Postgres.

## Consequências

- Data de nascimento e bairro juntos ainda são quase-identificadores. O dump circula só entre os integrantes.
- Qualquer coluna nova com identificador direto é recusada na extração e precisa de uma decisão explícita.
