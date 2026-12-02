# Acompanhamento de Pré-natal (DW)

Data warehouse sobre a qualidade do pré-natal das gestantes atendidas pelo SUS em São Carlos, orientado pelo indicador C3 do cofinanciamento federal da APS.

## Linguagem

### Gestação e indicador

**Gestação**:
Um acompanhamento de pré-natal registrado no E-SUS, contado uma vez só mesmo quando o registro foi copiado pela unificação de cidadãos ou aberto duas vezes para a mesma gravidez; é o grão de FatoAcompanhamento.
_Evitar_: pré-natal (como sinônimo do registro), gravidez, acompanhamento (como entidade)

**Gestante**:
A cidadã cadastrada no E-SUS a quem pertence uma Gestação; uma mesma gestante pode ter várias Gestações.
_Evitar_: paciente, cidadão (quando se fala especificamente da gestante)

**Desfecho**:
O encerramento registrado de uma Gestação; a data é a do registro, que pode vir semanas depois do parto.

**Tipo de Desfecho**:
A classificação de toda Gestação em Parto, Aborto, Em curso ou Não informado.
_Evitar_: desfecho (quando se quer dizer o tipo, não o registro)

**Gestação com aborto**:
Gestação com código de aborto registrado durante ela, ou encerrada antes de 22 semanas; continua no DW, mas fica fora das análises padrão, como na Nota C3.
_Evitar_: gestação excluída, gestação interrompida

**Gestação em curso**:
Gestação sem Desfecho cujo prazo de 294 dias a partir da DUM ainda não tinha terminado na Data de corte; fica fora das análises padrão, porque ainda não podia cumprir todas as boas práticas, e só entra na pontuação por período.
_Evitar_: gestação ativa, gestação aberta, gestação sem Desfecho (uma gestação vencida sem Desfecho não está em curso)

**Data de referência**:
A data em que a Gestação termina para o DW: o Desfecho ou a DUM + 294 dias, o que vier primeiro; também é o fim da janela em que os Procedimentos contam.
_Evitar_: data do desfecho (como sinônimo)

**Residência da Gestação**:
O endereço que estava no cadastro da Gestante na Data de referência; todos os Procedimentos da Gestação são associados a essa mesma residência, mesmo que a gestante tenha se mudado depois.
_Evitar_: endereço atual, endereço da gestante (sem data)

**Gestação ativa no período**:
Gestação, sem aborto, que em algum dia do período estava entre o primeiro Procedimento e a Data de referência + 42 dias (puerpério); é quem conta na pontuação por período.
_Evitar_: Gestação em curso (que se refere só à Data de corte)

**DUM**:
Data da última menstruação registrada no pré-natal; base de toda idade gestacional e de todo trimestre.

**Procedimento**:
Uma ocorrência que conta para as boas práticas modeladas: Consulta de pré-natal, teste rápido realizado ou Exame avaliado de sífilis, HIV, hepatite B ou C, ou Atividade em saúde bucal; é o grão de FatoProcedimento.
_Evitar_: atendimento (um atendimento pode conter vários Procedimentos ou nenhum)

**Boa prática**:
Um dos critérios A–K da Nota Metodológica C3; o DW modela A, B, G, H e K.

**Nota C3**:
A Nota Metodológica C3 que define o indicador e suas boas práticas, na versão recebida da prefeitura; é a referência das regras do DW.
_Evitar_: nota técnica, ficha do indicador

**Consulta de pré-natal**:
Dia em que a gestante teve atendimento individual presencial (na unidade ou no domicílio) por médico ou enfermeiro de equipe eSF ou eAP, com problema/condição de gestação registrado; vários atendimentos no mesmo dia são uma Consulta de pré-natal só, e um registro só com o código de procedimento de consulta não é Consulta de pré-natal. Consultas remotas não são carregadas.
_Evitar_: atendimento (genérico), consulta (sem qualificação)

**Atividade em saúde bucal**:
Atendimento odontológico individual presencial ou procedimento individual feito por cirurgião-dentista ou técnico/auxiliar de saúde bucal, durante a Gestação; escuta inicial e atividade coletiva não contam.
_Evitar_: consulta odontológica (exclui o procedimento), atendimento odontológico (como sinônimo)

**Exame avaliado**:
Exame cujo resultado foi registrado como avaliado em um atendimento; um exame apenas solicitado não conta para as boas práticas.
_Evitar_: exame realizado, exame solicitado (como sinônimo)

**Teste rápido**:
Teste de sífilis, HIV ou hepatite B/C feito e lido no próprio atendimento, sem laboratório; conta para as boas práticas na data em que foi registrado.
_Evitar_: exame (como sinônimo), TR

**Exame laboratorial**:
Exame de sífilis, HIV ou hepatite B/C processado em laboratório; só conta para as boas práticas como Exame avaliado, na data da avaliação.
_Evitar_: exame (sem qualificação), sorologia (como termo geral)

**Trimestre**:
Faixa da idade gestacional na data do registro, contada a partir da DUM: 1º até 13 semanas e 6 dias, 2º de 14 a 27 semanas e 6 dias, 3º a partir de 28 semanas; convenção do projeto, já que a Nota C3 não a define.

**Pontuação C3 parcial**:
Soma dos pontos das boas práticas modeladas (0 a 46); não é comparável às faixas oficiais do C3 (0 a 100).
_Evitar_: nota C3, pontuação C3 (sem "parcial")

### Fontes e carga

**Data de corte**:
O último instante coberto pelo backup do E-SUS; todo "hoje" do DW é a Data de corte.
_Evitar_: data atual, data da carga

**Período de análise**:
As Gestações com Data de referência a partir de 1º de janeiro de 2022; antes disso o PEC ainda estava sendo implantado em São Carlos.

**Staging**:
O banco local com o recorte extraído das fontes (E-SUS, CNES e Região Cidadã), de onde o ETL lê; o E-SUS de origem nunca é lido pelo ETL diretamente, e o Staging não contém nenhum identificador direto das pessoas.
_Evitar_: cópia, dump (como nome da camada)

**Região Cidadã**:
A divisão oficial de São Carlos em regiões, cada uma um conjunto de bairros, conforme o Relatório Anual da Prefeitura.

**Não mapeado**:
Região de um bairro informado que não tem correspondência comprovada com nenhuma região da Região Cidadã, como a área rural fora dos distritos; é diferente de "Não informado", que é o bairro ausente.
_Evitar_: sem região, desconhecido

**Unidade de saúde**:
Estabelecimento de saúde, identificado pelo código CNES, em que um Procedimento foi realizado. A unidade de uma Gestação é a da sua primeira Consulta de pré-natal.
_Evitar_: posto, estabelecimento (como nome do conceito), unidade (sem qualificação, quando ambíguo)

**UBS**:
Unidade de saúde básica do modelo tradicional, atendida por equipes de Atenção Primária (eAP).

**USF**:
Unidade de saúde básica da Estratégia Saúde da Família, atendida por equipes de Saúde da Família (eSF).
_Evitar_: tratar UBS e USF como sinônimos; o tipo cadastrado no CNES não as distingue
