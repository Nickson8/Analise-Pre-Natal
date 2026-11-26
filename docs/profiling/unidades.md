# Profiling: unidades de saúde (E-SUS e CNES)

Medido em 2026-11-15 a 2026-11-26 no backup do E-SUS (PEC 5.4.36, Data de corte 2026-05-12, role `dw_leitura`) e no CNES, competência **202609**. Só agregados. Universo: os Procedimentos aceitos (regras finais de [consultas e saúde bucal](consultas-bucal.md) e de [exames](exames.md)) das 8.399 Gestações carregadas ([profiling de Gestação](gestacao.md)).

## Resumo

- **39 unidades** aparecem nos Procedimentos: 35 UBS/USF (tipo CNES 02), o Ambulatório Materno Infantil Intermediário (431 exames), o Centro de Atendimento a Infecções Crônicas (63), o CAPS AD (7) e o Centro Municipal de Especialidades (3). As quatro últimas só têm exames.
- **Unidade nunca nula** nos Procedimentos aceitos. A unidade sai de `co_dim_unidade_saude_1` (atendimento individual, odonto, procedimentos do atendimento individual) e de `co_dim_unidade_saude` (Ficha de Procedimentos), via `tb_dim_unidade_saude.nu_cnes`.
- **Os 39 CNES casam com o CNES de São Carlos** depois de `lpad` para 7 dígitos. Só a UBS Faga está desativada (inativa no PEC e motivo de desativação 10 no CNES), com 21 Consultas de pré-natal no período.
- **Fontes:** `codigoCNES`, `nome` e `tipoUnidade` do E-SUS. CEP, rua, número e bairro do CNES, como no modelo da Entrega 1. O bairro cortado em 20 caracteres pelo CNES é completado pelo de-para de bairros ([profiling de bairros](bairros.md)), já que o E-SUS guarda o mesmo nome cortado.
- **`tipoUnidade`:** o tipo do CNES/PEC não separa UBS de USF, então a regra usa o prefixo do nome ([ADR 0007](../adr/0007-dimensao-unidade-tipo-e-bairro.md)).

## Problemas dos dados e como lidamos com eles

| # | Problema | Volume | Como lidamos | Onde está decidido |
|---|---|---|---|---|
| 1 | **O tipo do CNES não separa UBS de USF**: as 35 unidades básicas são todas "Centro de Saúde/Unidade Básica" (02), no CNES e no PEC | 35 de 39 unidades | `tipoUnidade` = "UBS" ou "USF" pelo prefixo do nome no E-SUS. Conferido pelos tipos de equipe ativas: as 11 "UBS" ativas têm eAP (76), e as 23 "USF" têm eSF (70), sem exceção. A UBS Faga não tem equipe ativa. As demais unidades recebem a descrição do tipo CNES | Q2, [ADR 0007](../adr/0007-dimensao-unidade-tipo-e-bairro.md) |
| 2 | **Bairro cortado em 20 caracteres no CNES** ("CONJUNTO HABITACIONA", "JARDIM CRUZEIRO DO S", "RESIDENCIAL ASTOLPHO", "RES DEP JOSE ZAVAGLI", "JARDIM SANTA MARIA I") | 7 de 39 unidades | Completado pelo de-para de bairros (`data/referencia/bairros.csv`). O E-SUS guarda o mesmo nome cortado, então a regra inicial (completar pelo E-SUS) foi descartada ([profiling de bairros](bairros.md), problema 7) | Q7, [ADR 0007](../adr/0007-dimensao-unidade-tipo-e-bairro.md) revisado, [ADR 0010](../adr/0010-bairros-por-de-para-manual.md) |
| 3 | **Unidade da primeira consulta inexistente**: Gestação sem nenhuma Consulta de pré-natal | cerca de 31 Gestações (0,4%) | Membro "Não informado" da Dimensão Unidade em FatoAcompanhamento | Q4 |
| 4 | **Mais de uma unidade no mesmo dia**, sem hora nos fatos | 12 Gestações com empate no 1º dia de consulta; 41 (Gestação, dia) de consulta; 4 (Gestação, SIGTAP, dia) de exame | Uma regra só: atendimento individual antes da Ficha de Procedimentos e, na mesma fonte, o menor id do fato (o primeiro gravado) | Q5 |
| 5 | **Número "S/N"** | 4 unidades (iguais no CNES e no PEC) | `NU_ENDERECO` do CNES já vem "S/N"; vazio também vira "S/N" | modelo (1.4.4) |
| 6 | **CEP genérico** do município | 1 unidade (Ambulatório Materno Infantil, 13560002) | Copiado como vem | — |
| 7 | **Unidade desativada** ainda presente nos fatos (UBS Faga) | 1 unidade, 21 consultas | Entra normalmente, com o endereço do CNES | Q9 |
| 8 | **Unidade sem par no CNES** | 0 hoje | `codigoCNES`, `nome` e `tipoUnidade` do E-SUS; CEP, rua, número, bairro e região "Não informado" | Q9 |
| 9 | **O cadastro do PEC tem 176 unidades** (SAMU, farmácia, centrais de regulação, clínicas inativas) | 137 nunca aparecem nos fatos | A dimensão só recebe as unidades referenciadas pelos fatos carregados | Q3 |

Conferência E-SUS × CNES: nas 70 unidades ativas do PEC, CEP, bairro (20 primeiros caracteres) e tipo batem 100% com o CNES 202605. As divergências (35 CEPs, 29 bairros, 2 tipos) estão só em unidades inativas que não aparecem nos fatos. Na 202609, as 39 unidades dos fatos continuam casando, com os mesmos tipos.

## Distribuição

Por unidade ([27](unidades/27-unidades-dos-procedimentos.md)): dias de Consulta de pré-natal, registros de Atividade em saúde bucal, Procedimentos de exame e Gestações cuja primeira Consulta de pré-natal foi na unidade. Total: 53.762 dias de consulta, 13.312 atividades em saúde bucal e 61.445 Procedimentos de exame. As maiores são a UBS Cidade Aracy (7.033 dias de consulta, 1.057 primeiras consultas), a UBS Redenção e a UBS Santa Felícia.

## Regras

> Consolidadas na [especificação do ETL](../especificacao-etl.md), que é a fonte vigente. Esta seção fica como registro do que o profiling decidiu.

### Dimensão Unidade

1. **Membros:** uma linha por `tb_dim_unidade_saude` referenciada pelos Procedimentos carregados ou pela primeira consulta, mais o membro "Não informado".
2. **`codigoCNES`:** `nu_cnes` do E-SUS, só dígitos, `lpad` para 7. É a chave de integração com o CNES (`CO_CNES`).
3. **`nome`:** `tb_unidade_saude.no_unidade_saude` (casada pelo CNES), como está no E-SUS.
4. **`tipoUnidade`:** `no_unidade_saude` começando com "UBS" → "UBS"; com "USF" → "USF"; senão, a descrição do `TP_UNIDADE` do CNES (`tipos-unidade-202609.csv`) em forma legível ("Clínica/Centro de especialidade", "Centro de atenção psicossocial", "Policlínica").
5. **`cepUnidade`, `ruaUnidade`, `numeroUnidade`:** `CO_CEP`, `NO_LOGRADOURO` e `NU_ENDERECO` do CNES 202609. Número vazio → "S/N".
6. **`bairroUnidade`** e **`regiaoUnidade`:** `NO_BAIRRO` do CNES pelo de-para de bairros, e os distritos pelo CEP. Ver as regras do [profiling de bairros](bairros.md).
7. **Sem par no CNES:** problema 8.

### Unidade nos fatos

- **FatoProcedimento:** a unidade do registro que originou o Procedimento. Quando o Procedimento junta registros de unidades diferentes (linha diária de Consulta de pré-natal, exame em FAI e Ficha de Procedimentos no mesmo dia), vale o desempate do problema 4.
- **FatoAcompanhamento:** a unidade da primeira Consulta de pré-natal da Gestação, com o mesmo desempate. Sem consulta → "Não informado".

## Para o ETL

- **CNES:** competência fixa **202609**. O recorte de São Carlos (`CO_MUNICIPIO_GESTOR` = 354890, 1.337 estabelecimentos, só as colunas usadas, sem CPF, telefone e e-mail) está versionado em `data/cnes/estabelecimentos-354890-202609.csv`, mais `data/cnes/tipos-unidade-202609.csv`. Os dois são gerados por `scripts/cnes_recorte.py`, a partir da base local (`--local`, arquivo bruto em `data/cnes/raw/`, fora do git) ou do FTP do DATASUS (range request, cerca de 90 MB).
- **E-SUS:** `tb_dim_unidade_saude` (para resolver o id dos fatos), `tb_unidade_saude` (nome e bairro) e, só para a conferência, `tb_tipo_unidade_saude`. Nada disso tem dado pessoal.
