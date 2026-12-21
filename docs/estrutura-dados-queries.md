# Estrutura de Dados para Queries

Este documento especifica os contratos de entrada e saída das queries SQL utilizadas pelo fluxo do **n8n** para ler e persistir a memória de longo prazo do agente **Chronus** no **Supabase (PostgreSQL)**.

---

## 1. Query de Leitura

Executada **antes** da chamada ao Agente de IA para carregar o contexto histórico necessário no prompt.

### Estrutura Retornada (Output)

A função SQL retorna um único valor `jsonb` com três propriedades: `recent_weeks`, `top_gaps` e `active_traits`. No workflow, o nó PostgreSQL usa `SELECT private.qry_read_agent_memory() AS memory;`, portanto o resultado do nó é uma linha com uma coluna chamada `memory`, cujo valor contém esse objeto.

#### Exemplo de Retorno

```json
{
  "recent_weeks": [
    {
      "id": 12,
      "week_start": "2026-11-30",
      "week_end": "2026-12-06",
      "resume": "Semana de alta consistência nas obrigações externas, mas com queda de disciplina matinal e distrações no período da tarde.",
      "action_plan": "Definir alarme longe da cama para acordar às 07:00 e bloquear redes sociais entre 14:00 e 17:00.",
      "week_gaps": [
        {
          "keyword": "atraso_acordar",
          "when_it_happened": "Segunda, quarta e sexta após dormir depois da 01:00",
          "is_closed": false,
          "closing_action": null
        },
        {
          "keyword": "distracao_celular",
          "when_it_happened": "Terça-feira entre 15:00 e 16:30",
          "is_closed": true,
          "closing_action": "Deixei o celular em outro cômodo durante os blocos de estudo"
        }
      ]
    }
  ],
  "top_gaps": [
    {
      "keyword": "atraso_acordar",
      "summary_when": "Dias seguintes a noites com sono após 00:30 | Início da manhã",
      "occurrences": 4,
      "last_week_end": "2026-12-06"
    },
    {
      "keyword": "distracao_celular",
      "summary_when": "Janelas ociosas no meio da tarde (14:00 - 17:00)",
      "occurrences": 3,
      "last_week_end": "2026-12-06"
    }
  ],
  "active_traits": [
    {
      "trait_key": "compromisso_externo",
      "description": "Alta taxa de execução quando há responsabilidade envolvida com terceiros (trabalho ou faculdade).",
      "learned_at": "2026-11-15T14:00:00.000Z"
    },
    {
      "trait_key": "pico_foco_manha",
      "description": "Maior rendimento cognitivo nas primeiras 3 horas após acordar bem descansado.",
      "learned_at": "2026-11-22T14:00:00.000Z"
    }
  ]
}
```

### Detalhamento dos Campos Retornados

1. **`recent_weeks` (`json[]` — últimas 2 semanas ordenadas por `week_end DESC`):**
   - `id` (`integer`): identificador do registro em `weekly_logs`.
   - `week_start` (`string` / `YYYY-MM-DD`): domingo inicial da semana auditada.
   - `week_end` (`string` / `YYYY-MM-DD`): sábado final da semana auditada.
   - `resume` (`string`): checkpoint objetivo resumindo o comportamento da semana sob a visão do agente.
   - `action_plan` (`string`): plano prático que havia sido definido para aquela semana.
   - `week_gaps` (`json[]`): lista de brechas registradas naquela semana:
     - `keyword` (`string`): identificador canônico da brecha.
     - `when_it_happened` (`string`): contexto objetivo de quando ocorreu naquela semana.
     - `is_closed` (`boolean`): indica se a brecha foi fechada naquela semana.
     - `closing_action` (`string | null`): ação concreta que fechou a brecha (quando `is_closed = true`).

2. **`top_gaps` (`json[]` — até 10 brechas ordenadas por `occurrences DESC`):**
   - `keyword` (`string`): chave única em `snake_case` (deve ser reutilizada pelo agente caso a brecha se repita).
   - `summary_when` (`string | null`): histórico consolidado dos momentos/gatilhos em que a brecha costuma ocorrer.
   - `occurrences` (`integer`): número total de semanas em que a brecha foi registrada.
   - `last_week_end` (`string | null` / `YYYY-MM-DD`): data final da última semana em que a brecha apareceu.

3. **`active_traits` (`json[]` — todas as características com `is_active = true`):**
   - `trait_key` (`string`): categoria/identificador curto da característica em `snake_case`.
   - `description` (`string`): descrição objetiva da característica comportamental atual do usuário.
   - `learned_at` (`string` / `ISO 8601`): data/hora em que a característica foi registrada.

> **Nota:** Caso o banco ainda esteja vazio (primeira execução), todas as três chaves retornam arrays vazios (`[]`).

---

## 2. Query de Escrita

Executada no ramo de memória após o Agente de IA gerar a análise, o plano de ação e os dados estruturados. A função de produção `private.qry_write_agent_memory(p_data jsonb)` não recebe nem verifica um parâmetro `is_test`. Para testes com rollback, existe uma função separada, `private.qry_test_write_agent_memory(p_data jsonb)`, descrita em [Banco PostgreSQL de teste](./banco-de-dados-teste.md).

### Estrutura Esperada como Entrada (`$1::jsonb`)

A query recebe um único parâmetro JSONB (`$1`) contendo o resumo da semana, o novo plano de ação, as brechas identificadas e eventuais atualizações de características do usuário.

#### Exemplo de Payload de Entrada

```json
{
  "week_start": "2026-12-07",
  "week_end": "2026-12-13",
  "resume": "Melhora expressiva no horário de acordar após ajustar a rotina noturna; queda pontual de foco na quinta à noite por cansaço acumulado.",
  "action_plan": "Manter o horário fixo de dormir às 23:30 e reduzir a carga de tarefas cognitivas após as 20:00 na quinta-feira.",
  "week_gaps": [
    {
      "keyword": "atraso_acordar",
      "when_it_happened": "Ocorreu apenas na segunda-feira; nos demais dias foi superado com horário fixo de dormir.",
      "is_closed": true,
      "closing_action": "Desligar telas às 23:00 e deixar o despertador longe da cama."
    },
    {
      "keyword": "fadiga_noturna",
      "when_it_happened": "Quinta-feira entre 20:00 e 22:00 após dia intenso de trabalho.",
      "is_closed": false,
      "closing_action": null
    }
  ],
  "traits": [
    {
      "trait_key": "resposta_rotina_noturna",
      "description": "Responde rapidamente a gatilhos ambientais de sono (horário fixo para desligar telas).",
      "is_active": true,
      "end_reason": null
    },
    {
      "trait_key": "pico_foco_manha",
      "description": "Maior rendimento cognitivo nas primeiras 3 horas após acordar bem descansado.",
      "is_active": false,
      "end_reason": "Substituído por padrão mais equilibrado entre manhã e início da tarde."
    }
  ]
}
```

### Detalhamento dos Campos de Entrada

| Campo                          | Tipo                    | Obrigatório           | Descrição / Regra de Preenchimento                                                                                                              |
| :----------------------------- | :---------------------- | :-------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------- |
| `week_start`                   | `string` (`YYYY-MM-DD`) | Sim                   | Data do domingo que inicia a semana auditada.                                                                                                   |
| `week_end`                     | `string` (`YYYY-MM-DD`) | Sim                   | Data do sábado que encerra a semana auditada (`>= week_start`).                                                                                 |
| `resume`                       | `string`                | Sim                   | Checkpoint objetivo (2 a 4 frases) do que ocorreu na semana na visão do agente.                                                                 |
| `action_plan`                  | `string`                | Sim                   | Plano prático objetivo definido para a próxima semana.                                                                                          |
| `week_gaps`                    | `array<object>`         | Não (pode ser `[]`)   | Lista de brechas identificadas ou fechadas na semana.                                                                                           |
| `week_gaps[].keyword`          | `string`                | Sim (se houver item)  | Palavra-chave curta em `snake_case`. Deve reutilizar uma `keyword` de `top_gaps` sempre que for o mesmo padrão.                                 |
| `week_gaps[].when_it_happened` | `string`                | Sim (se houver item)  | Texto objetivo indicando dias, horários ou gatilhos em que ocorreu na semana.                                                                   |
| `week_gaps[].is_closed`        | `boolean`               | Não (default `false`) | `true` se a brecha foi fechada nesta semana; `false` se permanece em aberto.                                                                    |
| `week_gaps[].closing_action`   | `string \| null`        | Não                   | Obrigatório quando `is_closed = true`: descreve objetivamente o que o usuário fez que fechou a brecha.                                          |
| `traits`                       | `array<object>`         | Não (pode ser `[]`)   | Lista de características aprendidas, atualizadas ou encerradas na semana.                                                                       |
| `traits[].trait_key`           | `string`                | Sim (se houver item)  | Identificador curto do tema da característica em `snake_case`.                                                                                  |
| `traits[].description`         | `string`                | Sim (se houver item)  | Descrição objetiva da característica. Se mudar em relação à versão ativa anterior, a antiga é encerrada automaticamente sem apagar o histórico. |
| `traits[].is_active`           | `boolean`               | Não (default `true`)  | `true` para manter/criar característica ativa; `false` para encerrar uma característica antiga sem removê-la do banco.                          |
| `traits[].end_reason`          | `string \| null`        | Não                   | Motivo objetivo pelo qual a característica deixou de ser válida (usado quando `is_active = false`).                                             |

### Retorno da Query de Escrita (Confirmação)

Ao finalizar a transação, `qry_write_agent_memory` retorna 1 linha de resumo da operação para auditoria no n8n:

```json
{
  "weekly_log_id": 13,
  "weekly_gaps_saved": 2,
  "traits_deactivated": 1,
  "traits_inserted": 1
}
```


### Envelope retornado pelo nó PostgreSQL

No workflow, a consulta usa o alias `memory`. Assim, ao inspecionar a saída do nó, as três listas ficam dentro de `memory`; não são três colunas independentes.

```sql
SELECT private.qry_read_agent_memory() AS memory;
```

A função limita `recent_weeks` a **duas** semanas, `top_gaps` a até dez itens e retorna somente `user_traits` ativos.
