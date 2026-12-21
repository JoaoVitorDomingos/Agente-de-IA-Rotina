# Fluxo Geral

Este documento descreve os caminhos de execução observados nos workflows `Chronus - main.json` (produção) e `Chronus - Test.json` (teste). Os dois mantêm a mesma arquitetura de memória, mas possuem diferenças nos nós de cálculo de datas e nas conexões/funções de banco utilizadas.

## Visão geral

O fluxo possui uma etapa de preparação de contexto antes do agente e dois ramos de saída independentes depois do agente:

1. **Preparação:** cálculo do período, consulta ao Notion, leitura da memória e montagem do contexto.
2. **Ramo de relatório:** geração do PDF e envio da mensagem/anexo pelo Telegram.
3. **Ramo de memória:** validação/preparação do objeto `memory_write` e persistência no PostgreSQL.

O ramo de memória parte diretamente da saída do AI Agent. Ele **não depende de uma conexão posterior ao envio do Telegram**. Portanto, a conclusão do envio não é uma condição explícita para executar a gravação.

[Diagrama Mermaid](../mermaid/fluxo-geral.mmd)

## 1. Disparo e cálculo de datas

Os dois workflows exportados configuram o gatilho semanal para domingo às **09:50** (`triggerAtHour: 9`, `triggerAtMinute: 50`). O JSON exportado não define o fuso horário da instância n8n; o horário efetivo depende da configuração dessa instância.

O intervalo analisado corresponde à semana definida pelos nós de cálculo de datas.

- **Produção — `Chronus - main.json`:** usa o nó `Cálculo das Datas`.
- **Teste — `Chronus - Test.json`:** usa `Normalizar datas`; o caminho manual também inclui `Datas Manuais`.

Os nomes são diferentes e devem ser considerados ao reutilizar código entre os workflows.

## 2. Busca e tratamento dos dados do Notion

O fluxo consulta os databases de rotina diária e análise semanal/diária no Notion. Os resultados são tratados e consolidados para formar o payload da semana enviado ao agente.

O tratamento mantém o contexto necessário para avaliar tarefas, observações e resumos diários, sem encaminhar indiscriminadamente toda a estrutura bruta retornada pela API.

## 3. Leitura e montagem da memória

Antes da chamada do AI Agent, o fluxo executa a leitura da memória e prepara o contexto:

1. Consulta `private.qry_read_agent_memory()`.
2. Recebe um valor JSONB com as propriedades `recent_weeks`, `top_gaps` e `active_traits`.
3. O nó `Contexto` combina o resultado da memória com os dados da semana.
4. O contexto combinado é enviado ao AI Agent.

A leitura retorna até duas semanas recentes, até dez brechas recorrentes e as características ativas. Consulte [Estrutura de Dados para Queries](./estrutura-dados-queries.md) para o contrato completo.

## 4. Agente de IA e saída estruturada

O AI Agent recebe os dados da semana e a memória recuperada. O Structured Output Parser define três partes na resposta:

- `mensagem_telegram`: texto da mensagem de entrega.
- `relatorio_pdf_markdown`: conteúdo do relatório que será convertido em PDF.
- `memory_write`: objeto estruturado para persistência, com `resume`, `action_plan`, `week_gaps` e `traits`.

Os dois workflows exportados possuem o mesmo system prompt e o mesmo exemplo de saída estruturada.

## 5. Ramo de relatório: PDF e Telegram

A saída do AI Agent segue pelo ramo de relatório:

1. O Markdown é enviado ao serviço de geração de PDF.
2. O fluxo recupera o arquivo gerado.
3. O Telegram envia a mensagem e o PDF ao tópico configurado.

Esse ramo representa a entrega do relatório. Ele não é o predecessor do ramo de memória.

## 6. Ramo de memória: preparação e persistência

Em um ramo separado, a saída do agente segue para `Preparar Memória` e depois para o nó PostgreSQL de escrita.

O script de preparação valida os campos do objeto `memory_write`, obtém o intervalo semanal e monta o parâmetro JSONB esperado pela função SQL.

**Diferença entre os workflows:** o script versionado referencia o nó `Cálculo das Datas`, nome utilizado em produção. No workflow de teste, o nó correspondente é `Normalizar datas`; ao reutilizar o script nesse ambiente, ajuste a referência ou adapte o código para selecionar o nó correto.

- **Produção:** o ramo usa `Salvar Memória` e a função `private.qry_write_agent_memory(p_data)`.
- **Teste:** o workflow contém nós de banco de teste e nós específicos de função de teste. Verifique as conexões do JSON antes de executar: os nós com sufixo `DB & Fun Test` existem para validação isolada e não devem ser presumidos como parte do caminho conectado principal.

A função SQL grava/atualiza o registro semanal, relaciona as brechas à semana e mantém o histórico de características. A recorrência de uma brecha só é incrementada quando a relação daquela brecha com a semana é nova.

## 7. Observações operacionais

- Os ramos de relatório e memória partem do agente; não documente a escrita como uma etapa posterior ao Telegram.
- A topologia representa ramos distintos no workflow. Não significa que o n8n os execute simultaneamente; a ordem efetiva segue a configuração de execução do workflow.
- O horário 09:50 é o valor exportado no nó de agendamento, não uma afirmação sobre o horário local sem conhecer o fuso da instância.
- Os detalhes de ambiente, funções SQL e validação de escrita estão em [Banco PostgreSQL de teste](./banco-de-dados-teste.md).
