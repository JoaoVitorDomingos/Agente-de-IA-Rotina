# Arquitetura de Memória

Este documento registra as decisões técnicas, a estrutura do banco de dados, as regras de leitura e escrita e os limites operacionais definidos para implementar memória persistente no agente de auditoria semanal (**Chronus**) no n8n.

## 1. Objetivo da Memória

O sistema de memória tem como objetivo fazer com que o Chronus deixe de tratar cada domingo como uma análise isolada e passe a construir continuidade ao longo do tempo. Com a memória persistente, o agente torna-se capaz de:

* **Não perder contexto entre semanas:** compreender o que ocorreu na semana anterior por meio de um resumo objetivo (checkpoint) e lembrar do plano prático proposto anteriormente.
* **Conectar e evoluir planos de ação:** avaliar se o plano anterior funcionou, mantê-lo, ajustá-lo ou substituí-lo com base nos resultados reais observados.
* **Identificar padrões e recorrências:** reconhecer as brechas mais comuns do usuário, em quais dias ou horários elas costumam aparecer e se uma brecha que havia sido fechada voltou a ocorrer.
* **Conhecer o perfil do usuário ao longo do tempo:** registrar características comportamentais aprendidas sobre o usuário sem apagar o histórico antigo, permitindo traçar um perfil evolutivo em funcionalidades futuras.

## 2. Banco de Dados: PostgreSQL

A memória utiliza um banco **PostgreSQL** com estrutura relacional pelos seguintes motivos:

* **Previsibilidade e consultas exatas:** permite ordenar semanas cronologicamente, contar ocorrências de brechas e cruzar relacionamentos entre semanas, brechas e ações vencedoras com precisão.
* **Integridade referencial:** evita a duplicidade de brechas escritas de formas diferentes e mantém o histórico devidamente relacionado.
* **Integração com n8n:** possibilita ler e gravar dados diretamente pelos nós PostgreSQL dentro do fluxo de automação.

## 3. Estrutura do Banco de Dados

O banco é composto por **4 tabelas relacionais**:

1. **`WEEKLY_LOGS`:** armazena o checkpoint semanal (`resume`), o plano de ação definido para a próxima semana (`action_plan`) e o período analisado (`week_start` a `week_end`, de domingo a sábado).
2. **`GAPS`:** catálogo canônico de brechas únicas. Cada brecha possui uma `keyword` normalizada (`UNIQUE`), um resumo geral de quando costuma ocorrer (`summary_when`), o contador de recorrência (`occurrences`) e a última semana em que apareceu (`last_week_end`).
3. **`WEEKLY_GAPS`:** tabela intermediária que registra cada ocorrência de uma brecha em uma semana específica. Permite rastrear exatamente em quais semanas a brecha ocorreu, quando aconteceu naquela semana (`when_it_happened`), se foi fechada (`is_closed`) e qual ação resolveu o problema (`closing_action`). Também suporta o ciclo completo de **acontecer → fechar → voltar a ocorrer**, criando um novo registro semanal sem apagar o histórico anterior.
4. **`USER_TRAITS`:** armazena características aprendidas sobre o usuário. Registros antigos nunca são apagados: quando uma característica deixa de ser válida ou evolui, ela é marcada como inativa (`is_active = false`) com data de encerramento (`ended_at`) e motivo (`end_reason`), preservando o histórico completo para uma futura funcionalidade de perfil comportamental.

### Diagrama Entidade-Relacionamento (ER)

```mermaid
erDiagram
    WEEKLY_LOGS ||--o{ WEEKLY_GAPS : "registra"
    GAPS ||--o{ WEEKLY_GAPS : "ocorre_em"

    WEEKLY_LOGS {
        bigint id PK
        date week_start UK
        date week_end UK
        text resume
        text action_plan
        timestamptz created_at
    }

    GAPS {
        bigint id PK
        text keyword UK
        text summary_when
        integer occurrences
        date last_week_end
        timestamptz updated_at
    }

    WEEKLY_GAPS {
        serial id PK
        bigbigint weekly_log_id FK
        bigbigint gap_id FK
        text when_it_happened
        boolean is_closed
        text closing_action
        timestamptz created_at
    }

    USER_TRAITS {
        serial id PK
        text trait_key
        text description
        boolean is_active
        timestamptz learned_at
        timestamptz ended_at
        text end_reason
    }
```

Arquivo do diagrama: [memory-er.mmd](./../mermaid/memory-er.mmd)

## 4. Como Funciona o Acesso (Leitura e Escrita no Fluxo)

A arquitetura separa claramente o papel da **IA (interpretar e sintetizar)** da responsabilidade do **n8n + SQL (consultar e persistir com segurança)**.

### Etapa de Leitura (Antes do Agente Gerar o Relatório)

* **Arquitetura escolhida:** Injeção prévia via queries no fluxo do n8n (antes do nó do AI Agent), em vez de permitir que o agente consulte o banco livremente via tools ou utilize o sub-nó padrão *Chat Memory*.
* **Justificativa técnica:** garante previsibilidade total, evita que o agente esqueça de buscar dados ou execute consultas redundantes, reduz a latência e mantém o consumo de tokens sob controle.
* **Dados carregados no contexto do Chronus:**
  1. Os registros das **últimas 2 semanas** de `WEEKLY_LOGS` junto com suas ocorrências em `WEEKLY_GAPS` (trazendo o `resume` checkpoint, o `action_plan` anterior, as brechas recentes e as ações que fecharam brechas).
  2. O catálogo de brechas recorrentes (`GAPS`) ordenado por `occurrences DESC` (trazendo as `keywords` existentes para o agente reutilizar e evitar sinônimos duplicados).
  3. Todas as características atualmente ativas em `USER_TRAITS` (`WHERE is_active = true`).

### Etapa de Escrita (Após a Geração da Análise e Plano de Ação)

* **Arquitetura escolhida:** O agente gera os dados de memória em **formato estruturado (JSON)** junto com sua saída (via *Structured Output*), e os nós do n8n executam as queries parametrizadas (`INSERT` / `UPSERT`) no PostgreSQL.
* **Dados persistidos a cada execução semanal:**
  1. Criação ou atualização do registro da semana em `WEEKLY_LOGS` com o checkpoint (`resume`) e o novo `action_plan`.
  2. Registro das brechas da semana em `WEEKLY_GAPS` (incluindo `when_it_happened`, `is_closed` e `closing_action` quando alguma brecha for fechada).
  3. Atualização do catálogo `GAPS`: caso a `keyword` já exista, atualiza `last_week_end` e `summary_when`; `occurrences` só é incrementado quando a relação entre a brecha e a semana é inserida pela primeira vez. Reprocessar a mesma semana/brecha atualiza a relação existente sem incrementar novamente.
  4. Atualização de `USER_TRAITS`: insere novas características ativas ou encerra (`is_active = false`, `ended_at`, `end_reason`) características antigas que mudaram.

## 5. Regras, Limites e Proteções

Para manter a memória limpa, confiável e econômica em tokens ao longo do tempo, aplicam-se os seguintes limites e regras:

1. **Objetividade obrigatória:** relatórios inteiros ou textos longos não devem ser salvos na memória. Resumos, planos de ação, janelas de ocorrência (`when_it_happened`) e características devem ser armazenados sempre em frases curtas e objetivas.
2. **Padronização de palavras-chave (`keyword`):** as brechas no catálogo `GAPS` utilizam identificadores curtos em `snake_case` (ex.: `atraso_acordar`, `distracao_tarde`). O agente recebe a lista atual no prompt e é instruído a reutilizar chaves existentes sempre que o padrão identificado for o mesmo.
3. **Janela de leitura limitada:** o prompt recebe apenas as **últimas 2 semanas** completas, o **Top 10 brechas mais recorrentes** e apenas as **características ativas** (`is_active = true`), evitando estourar o contexto ou poluir o raciocínio com histórico antigo irrelevante.
4. **Idempotência semanal:** as restrições `UNIQUE (week_start, week_end)` em `WEEKLY_LOGS` e `UNIQUE (weekly_log_id, gap_id)` em `WEEKLY_GAPS` impedem duplicar o período e a mesma relação de brecha dentro da semana.

## 6. Integração observada nos workflows

A leitura ocorre antes do AI Agent. O nó `Contexto` combina a memória retornada com o payload da semana e encaminha esse contexto ao agente.

Depois do agente, o workflow se divide em dois ramos distintos:

- **Relatório:** geração do PDF e envio pelo Telegram.
- **Memória:** preparação/validação de `memory_write` e execução da função de escrita PostgreSQL.

A escrita não está conectada como uma etapa posterior ao envio do Telegram. Os ramos partem da saída do agente; a configuração de execução do n8n determina a ordem em que são processados, portanto a topologia não deve ser interpretada como garantia de execução simultânea.

Há também uma diferença de nomes entre os ambientes: produção usa `Cálculo das Datas`, enquanto o workflow de teste usa `Normalizar datas` (com caminho manual em `Datas Manuais`). O script `scripts/prepare-memory.js` referencia o nome de produção e precisa ser adaptado ao workflow de teste se for reutilizado sem alterações.
