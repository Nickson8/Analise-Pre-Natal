# Staging pseudonimizado por construção e distribuído por dump

Os colegas trabalham sobre cópias do Staging ([ADR 0002](0002-staging-local-entre-esus-e-etl.md)), então o Staging sai da VM e circula entre os integrantes. Decidimos que a extração **nunca** traz identificadores diretos: nome, CPF, CNS, telefone, e-mail, logradouro, número e complemento. Ficam os ids internos do PEC sem hash, que fora do PEC já são pseudônimos, a data de nascimento completa, necessária para a idade no Desfecho, e o **CEP completo da residência**, com o bairro e o município, porque o modelo tem o atributo `cep` e a região dos distritos sai do CEP ([ADR 0010](0010-bairros-por-de-para-manual.md)). O bloqueio de colunas por nome do `esus-query` vale também para a extração, como rede de segurança, e o SQL de extração lista as colunas explicitamente, nunca usa `*`.

Assim, o Staging fica pseudonimizado sem uma etapa de pseudonimização à parte. Ele é distribuído como um `pg_dump -Fc` do banco `staging`, numa pasta privada do grupo no Google Drive, nunca pelo git, e é restaurado por `staging-restore`. O DW não é distribuído: cada integrante o gera localmente a partir do Staging, e a geração é determinística.

## Opções consideradas

- **Extrair tudo e pseudonimizar depois** (hash de ids, remoção de colunas): é uma etapa a mais que pode ser esquecida e deixa dados pessoais no Staging de quem extraiu.
- **Parquet em vez de dump do Postgres:** exigiria outra camada de leitura, sem ganho, porque o Staging já é Postgres.

## Consequências

- Data de nascimento, CEP e bairro juntos são quase-identificadores fortes (um CEP de 8 dígitos costuma ser um trecho de rua). O dump circula só entre os integrantes.
- Qualquer coluna nova com identificador direto é recusada na extração e precisa de uma decisão explícita.

## Revisão (2026-11-26)

A primeira versão deste ADR tirava o CEP do Staging. Na especificação fonte→alvo, isso contradizia o atributo `cep` da Localidade Residencial e a regra de distrito do ADR 0010 (13578 → Região 8, 13579 → Região 9). Ficou decidido trazer o CEP completo, em vez de guardar só o prefixo de 5 dígitos ou tirar o `cep` do modelo, aceitando um quase-identificador mais forte num dump que já circula só entre os integrantes.
