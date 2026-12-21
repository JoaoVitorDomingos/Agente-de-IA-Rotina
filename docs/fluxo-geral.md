# Fluxo Geral

```mermaid
flowchart LR
    A((1. Trigger)) -->|Domingo 09:50| B[2. Cálculo de Datas]
    B -->|Range Semanal| C[3. Conexão Notion]
    C -->|Obter Rotinas| D1[Database 2: Rotina Diária]
    C -->|Obter Resumos| D2[Database 3: Análise]
    D1 --> E[4. Tratamento de Dados]
    D2 --> E

    B -->|Range / Contexto| M1[5. Leitura Memória qry_read_agent_memory]
    M1 -->|JSON Memória| X[6. Contexto]

    E -->|Payload Semana| X
    X -->|Contexto completo| F[7. Agente de IA Chronus]

    F -->|Enviar relatório| G[8. Gerador de PDF]
    G -->|Mensagem + Anexo PDF| H[9. Telegram]

    F -->|Salvar memória| M3[10. Preparar JSON Escrita]
    M3 -->|JSON $1| M4[11. Escrita Memória qry_write_agent_memory]
```

[Diagrama](../mermaid/fluxo-geral.mmd)

[Diagrama do fluxo de dados do Notion](../mermaid/fluxo-notion.mmd)

---

## 🛠️ Detalhamento das Etapas

### 1. Trigger (Disparo)

- **Frequência:** Semanal, executado **todo domingo às 09:50**.
- **Intervalo de Análise:** A semana anterior completa, cobrindo de **domingo passado até sábado (dia imediatamente anterior)**.
- **Fuso horário:** o horário efetivo depende da configuração de timezone da instância n8n.

### 2. Cálculo Dinâmico de Datas

- **Função:** Nó de código (JavaScript/Code Node) executado antes das consultas ao Notion e à memória.
- **Objetivo:** Calcular dinamicamente as datas inicial (`start_date`) e final (`end_date`) do período semanal, além da data atual, formatadas para uso nos filtros e no contexto.
- **Saída:** intervalo da semana anterior completa, de domingo a sábado.

### 3. Conexão e Busca no Notion (Estrutura Multi-Database)

A busca realiza a extração do período em dois databases distintos, em ramos independentes que se reencontram no nó de Merge:

- **Database 2 (Rotina Diária):**
  - **Nó:** `GET Rotina1`.
  - **Retorno:** múltiplos itens, correspondentes às atividades individuais da semana.
  - **Foco de análise:** tarefas programadas, horários, status de conclusão (`Concluído: Sim/Não`) e o campo de texto **Observações**.

- **Database 3 (Análise):**
  - **Nó:** `GET Analise1`, seguido de `GET conteúdo md1`.
  - **Retorno:** registros diários de análise e o conteúdo Markdown das páginas.
  - **Foco de análise:** métricas de produtividade, dados utilizados nos gráficos e resumos diários registrados nas páginas.

### 4. Tratamento de Dados

- **Nó:** `Merge1` recebe os resultados dos dois ramos do Notion; em seguida, `Tratamento de dados1` organiza os dados.
- **Objetivo:** limpar a estrutura bruta retornada pela API, extrair o payload relevante para a IA e reduzir dados desnecessários.
- **Saída esperada:** dados das rotinas e seus respectivos conteúdos/resumos de análise, consolidados para o período.

### 5. Leitura de Memória

- **Nó:** `GET Memory` (PostgreSQL).
- **Função:** executa `SELECT private.qry_read_agent_memory() AS memory;`.
- **Objetivo:** recuperar as semanas recentes (`resume`, plano de ação anterior e ocorrências/fechamento de brechas), as brechas recorrentes (`top_gaps`) e as características ativas (`active_traits`).
- **Retorno:** um objeto JSONB com `recent_weeks`, `top_gaps` e `active_traits`, disponibilizado sob a propriedade `memory`.

### 6. Contexto

- **Nó:** `Contexto` (Merge).
- **Entradas:** recebe os dados tratados do Notion e o resultado da leitura da memória.
- **Objetivo:** reunir o payload da semana e a memória recuperada em um único contexto para o agente.
- **Saída:** contexto consolidado encaminhado ao Agente de IA Chronus.

### 7. Agente de IA (Chronus)

- **Nó:** `AI Agent1`.
- **Entrada:** contexto consolidado pelo nó `Contexto`.
- **Processamento:** analisa a semana considerando produtividade, observações, resumos diários e histórico de memória.
- **Output:** produz o relatório da semana e os dados estruturados necessários para a persistência da memória.

### 8. Geração do Documento PDF

- **Nó:** `POST Criar PDF1`, seguido de `GET PDF1`.
- **Função:** envia o relatório em Markdown ao serviço de geração de PDF e recupera o arquivo gerado em formato binário.
- **Objetivo:** preparar o documento que será anexado à mensagem de entrega.

### 9. Telegram (Entrega)

- **Nó:** `Envio de msg1`.
- **Destino:** grupo do Telegram configurado com tópicos (supergrupo).
- **Entrega final:** envia a mensagem de conclusão da análise e o arquivo PDF ao tópico configurado.

### 10. Preparar JSON de Escrita

- **Nó:** `Preparar Memória` (Code).
- **Função:** valida e organiza os campos estruturados de memória produzidos pelo agente.
- **Objetivo:** montar o objeto JSON esperado pela função SQL, contendo o período semanal, `resume`, `action_plan`, `week_gaps` e `traits`.

### 11. Escrita de Memória

- **Nó:** `Salvar Memória` (PostgreSQL).
- **Função:** executa `private.qry_write_agent_memory(p_data jsonb)` com o payload preparado.
- **Objetivo:** persistir o checkpoint semanal, relacionar as brechas à semana e manter o histórico de características.
- **Observação:** este ramo parte diretamente da saída do Agente de IA; a escrita não é uma etapa condicionada à conclusão do envio pelo Telegram.
