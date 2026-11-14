# Acompanhamento de Pré-natal (DW)

Data warehouse sobre a qualidade do pré-natal das gestantes atendidas pelo SUS em São Carlos, orientado pelo indicador C3 do cofinanciamento federal da APS.

## Linguagem

### Gestação e indicador

**Gestação**:
Um acompanhamento de pré-natal registrado no E-SUS, identificado por `co_seq_pre_natal`; é o grão de FatoAcompanhamento.
_Evitar_: pré-natal (como sinônimo do registro), gravidez, acompanhamento (como entidade)

**Gestante**:
A cidadã cadastrada no E-SUS a quem pertence uma Gestação; uma mesma gestante pode ter várias Gestações.
_Evitar_: paciente, cidadão (quando se fala especificamente da gestante)

**Desfecho**:
O encerramento registrado de uma Gestação (parto, aborto etc.).

**Gestação com aborto**:
Gestação cujo Desfecho é um aborto; continua no DW, mas fica fora das análises padrão, como na Nota C3.
_Evitar_: gestação excluída, gestação interrompida

**Gestação em curso**:
Gestação sem Desfecho registrado até a Data de corte.
_Evitar_: gestação ativa, gestação aberta

**Data de referência**:
A data que representa a Gestação: a data do Desfecho ou, sem Desfecho, a DUM + 294 dias.

**DUM**:
Data da última menstruação registrada no pré-natal; base de toda idade gestacional e de todo trimestre.

**Procedimento**:
Uma ocorrência que conta para as boas práticas modeladas: Consulta de pré-natal, teste rápido realizado ou Exame avaliado de sífilis, HIV, hepatite B ou C, ou atividade em saúde bucal (cirurgião-dentista ou técnico/auxiliar de saúde bucal); é o grão de FatoProcedimento.
_Evitar_: atendimento (um atendimento pode conter vários Procedimentos ou nenhum)

**Boa prática**:
Um dos critérios A–K da Nota Metodológica C3; o DW modela A, B, G, H e K.

**Nota C3**:
A Nota Metodológica C3 que define o indicador e suas boas práticas, na versão recebida da prefeitura; é a referência das regras do DW.
_Evitar_: nota técnica, ficha do indicador

**Consulta de pré-natal**:
Atendimento individual (presencial, domiciliar ou remoto) por médico ou enfermeiro com problema/condição de gestação registrado; um registro só com o código de procedimento de consulta não é uma Consulta de pré-natal.
_Evitar_: atendimento (genérico), consulta (sem qualificação)

**Exame avaliado**:
Exame cujo resultado foi registrado como avaliado em um atendimento; um exame apenas solicitado não conta para as boas práticas.
_Evitar_: exame realizado, exame solicitado (como sinônimo)

**Trimestre**:
Faixa da idade gestacional na data do registro, contada a partir da DUM: 1º até 13 semanas e 6 dias, 2º de 14 a 27 semanas e 6 dias, 3º a partir de 28 semanas; convenção do projeto, já que a Nota C3 não a define.

**Pontuação C3 parcial**:
Soma dos pontos das boas práticas modeladas (0 a 46); não é comparável às faixas oficiais do C3 (0 a 100).
_Evitar_: nota C3, pontuação C3 (sem "parcial")

### Fontes e carga

**Data de corte**:
O último instante coberto pelo backup do E-SUS; todo "hoje" do DW é a Data de corte.
_Evitar_: data atual, data da carga

**Staging**:
O banco local com o recorte extraído das fontes, de onde o ETL lê; o E-SUS de origem nunca é lido pelo ETL diretamente.
_Evitar_: cópia, dump (como nome da camada)

**Região Cidadã**:
A divisão oficial de São Carlos em regiões, cada uma um conjunto de bairros, conforme o Relatório Anual da Prefeitura.
