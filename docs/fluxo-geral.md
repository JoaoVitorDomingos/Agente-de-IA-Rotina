# Fluxo Geral

```mermaid
flowchart LR
    A((1. Trigger)) -->|Domingo 11:50| B[2. Cálculo de Datas]
    B -->|Range Semanal| C[3. Conexão Notion]
    C -->|Obter Rotinas| D1[Database 2: Rotina Diária]
    C -->|Obter Resumos| D2[Database 3: Análise]
    D1 --> E[4. Tratamento de Dados]
    D2 --> E

    B -->|Range / Contexto| M1[5. Leitura Memória qry_read_agent_memory]
    M1 -->|JSON Memória| M2[6. Formatar Bloco Memória]

    E -->|Payload Semana| F[7. Agente de IA Chronus]
    M2 -->|Bloco Memória| F

    F -->|Relatório + Dados Memória| G[8. Gerador de PDF]
    G -->|Mensagem + Anexo PDF| H[9. Telegram]

    H -->|Entrega Concluída| M3[10. Preparar JSON Escrita]
    M3 -->|JSON $1| M4[11. Escrita Memória qry_write_agent_memory]

```

[Diagrama](../mermaid/fluxo-geral.mmd)

---

## 🛠️ Detalhamento das Etapas

### 1. Trigger (Disparo)

- **Frequência:** Semanal, executado **todo domingo às 11:50**.
- **Intervalo de Análise:** A semana anterior completa, cobrindo de **domingo passado até sábado (dia imediatamente anterior)**.

### 2. Cálculo Dinâmico de Datas (Ponto de Atenção)

- **Função:** Nó de código (JavaScript/Code Node) executado antes da busca no Notion.
- **Objetivo:** Calcular dinamicamente as variáveis de data inicial (`start_date`) e data final (`end_date`) formatadas (ISO 8601 / `YYYY-MM-DD`) para garantir que o filtro traga estritamente a semana correta sem puxar históricos desnecessários.

### 3. Conexão e Busca no Notion (Estrutura Multi-Database)

A busca realiza a extração do range de datas em **dois databases distintos**:

- **Database 2 (Rotina Diária):**
  - **Retorno:** Múltiplos itens (todas as atividades individuais da semana).
  - **Foco de Análise:** Tarefas programadas, horários, status de conclusão (`Concluído: Sim/Não`) e o **campo de texto "Observações"** (anotações de exceções e desvios).

- **Database 3 (Análise):**
  - **Retorno:** **7 itens** (um item consolidado para cada dia da semana).
  - **Foco de Análise:** Métrica de produtividade do dia, dados utilizados para os gráficos e o **Resumo Diário registrado na página**.

### 4. Tratamento e Limpeza de Dados (Nó Intermediário)

- **Função:** Filtro e formatador de JSON (Item Lists / Code Node).
- **Objetivo:** Limpar a estrutura bruta da API do Notion, extraindo apenas o payload relevante para a IA, otimizando o consumo de tokens e evitando alucinações.
- **Saída esperada:** Um JSON consolidado unindo as tarefas do Database 2 com seus respectivos resumos diários do Database 3.

### 5. Leitura de Memória

- **Função:** Consulta estruturada no banco de dados (Supabase / PostgreSQL) executada antes da chamada do agente.
- **Objetivo:** Recuperar as últimas semanas analisadas (checkpoint `resume`, plano de ação anterior e ocorrências/fechamento de brechas), as brechas mais recorrentes (`gaps`) e as características ativas do usuário (`user_traits`).

### 6. Formatar Bloco de Memória

- **Função:** Nó de formatação no n8n.
- **Objetivo:** Converter o retorno JSON da `qry_read_agent_memory` em um bloco de texto objetivo e enxuto para ser injetado no contexto do Chronus junto ao payload da semana.

### 7. Agente de IA (Chronus)

Processa o histórico da semana e a memória recuperada para calcular duas métricas fundamentais:

- **Produtividade Pura:** Porcentagem fria de tarefas marcadas como concluídas no Database 2.
- **Produtividade Real:** Cálculo qualitativo baseado na leitura das **Observações (DB 2)** e do **Resumo Diário (DB 3)**. A IA identifica se uma tarefa deixou de ser feita porque foi substituída por outra necessidade real, ajustando a métrica sem penalizar o usuário.

**Output da IA:**

1. **Resumo Geral da Semana** (visão macro).
2. **Brechas de Procrastinação & Pontos de Falha** (horários ou padrões recorrentes de baixa execução).
3. **Feedbacks Positivos** (reconhecimento de constância).
4. **Sugestões e Ideias de Melhoria** para a próxima semana (plano de ação).
5. **Dados Estruturados de Memória** para posterior persistência após a conclusão do fluxo.

### 8. Geração do Documento PDF

- **Função:** Nó de conversão (HTML to PDF / Markdown to PDF).
- **Objetivo:** Receber a análise completa formatada em Markdown gerada pela IA e converter em um arquivo PDF binário para ser anexado ao envio.

### 9. Telegram (Entrega)

- **Destino:** Grupo do Telegram configurado com **Tópicos (Supergrupo)**.
- **Configuração do Nó:**
- **Chat ID:** ID numérico do grupo (ex: `-100xxxxxxxxxx`).
- **Message Thread ID:** ID específico do tópico/canal criado para o bot.

- **Entrega final:** Mensagem formatada no tópico informando a conclusão da análise + arquivo **PDF** anexado.

### 10. Preparar JSON de Escrita

- **Função:** Nó de preparação/validação executado **somente após** o envio no Telegram ser concluído.
- **Objetivo:** Montar o payload JSON estrito conforme o contrato da query (checkpoint semanal, plano de ação, brechas da semana, ações que fecharam brechas e características do usuário), sem depender de decisão do LLM sobre quando salvar e evitando gravações parciais em caso de falha nas etapas anteriores.

### 11. Escrita de Memória

- **Função:** Execução da query transacional no Supabase/PostgreSQL ao final do fluxo.
- **Objetivo:** Persistir `weekly_logs`, atualizar/incrementar `gaps`, registrar as ocorrências em `weekly_gaps` e versionar/atualizar `user_traits` preservando o histórico.
