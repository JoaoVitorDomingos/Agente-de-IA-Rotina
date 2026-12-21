# Banco PostgreSQL de teste do Chronus

Este documento descreve a infraestrutura PostgreSQL local adicionada ao Chronus na branch `feat/memory`, incluindo inicialização com Docker Compose, configuração de acesso, estrutura relacional, funções de memória e procedimentos de inspeção e validação.

> **Escopo:** este banco é um ambiente local de desenvolvimento/testes. O `Chronus - Test.json` contém nós conectados a esse banco para leitura e escrita. O `Chronus - main.json` representa o workflow de produção e utiliza suas próprias credenciais PostgreSQL; este documento não presume que o banco Docker local seja o banco de produção.

## 1. Visão geral

A infraestrutura utiliza PostgreSQL 17 em um container Docker, conectado à rede Docker compartilhada `chronus-network`. O volume nomeado `chronus_test_data` mantém os dados mesmo quando o container é recriado.

| Propriedade | Valor |
|---|---|
| Serviço Compose | `postgres` |
| Container | `chronus-postgres-test` |
| Imagem | `postgres:17` |
| Banco inicial | `chronus_test` |
| Usuário inicial | `chronus_admin` |
| Porta no host | `5433` |
| Porta no container | `5432` |
| Volume | `chronus_test_data` |
| Rede externa | `chronus-network` |
| Alias na rede | `chronus-postgres` |

A configuração está em `db/docker-compose.yml`. As credenciais são fornecidas por variáveis de ambiente e não devem ser versionadas.

## 2. Pré-requisitos

- Docker Engine ou Docker Desktop em execução.
- Docker Compose v2.
- Rede Docker `chronus-network`, compartilhada com o container do n8n.
- Uma senha local definida para o usuário do banco.

A rede é declarada como externa no Compose. Se ainda não existir, crie-a uma única vez:

```bash
docker network create chronus-network
```

Se a rede já existir, não execute novamente; basta confirmar:

```bash
docker network inspect chronus-network
```

## 3. Configurar e iniciar o container

A partir da raiz do repositório:

1. Copie o arquivo de exemplo:

   ```bash
   cp db/.env.example db/.env
   ```

   No PowerShell, também é possível copiar com:

   ```powershell
   Copy-Item db/.env.example db/.env
   ```

2. Edite `db/.env` e defina uma senha forte em `POSTGRES_PASSWORD`. Os valores iniciais de banco e usuário já estão exemplificados no arquivo.

3. Inicie o serviço:

   ```bash
   docker compose -f db/docker-compose.yml up -d
   ```

   Execute o comando na raiz do repositório. O Compose carrega o arquivo `db/.env` associado ao diretório do projeto/arquivo Compose; se a sua instalação não o localizar automaticamente, informe explicitamente:

   ```bash
   docker compose --env-file db/.env -f db/docker-compose.yml up -d
   ```

4. Confira o estado:

   ```bash
   docker compose -f db/docker-compose.yml ps
   docker logs chronus-postgres-test
   ```

5. Aguarde o healthcheck ficar saudável. O healthcheck executa `pg_isready` com o usuário e banco configurados.

### Persistência e ciclo de vida

Os dados ficam no volume nomeado `chronus_test_data`. Parar ou recriar o container não apaga esse volume.

- Parar: `docker compose -f db/docker-compose.yml stop`
- Iniciar novamente: `docker compose -f db/docker-compose.yml start`
- Remover o container/rede do serviço sem apagar o volume: `docker compose -f db/docker-compose.yml down`
- **Apagar também os dados:** `docker compose -f db/docker-compose.yml down -v`

O último comando é destrutivo e remove o volume persistente; use-o somente quando quiser reiniciar o banco do zero.

## 4. Conectar ao banco

### 4.1. A partir do computador (pgAdmin ou psql)

Como a porta do host é mapeada para `5433`, use:

| Campo | Valor |
|---|---|
| Host | `localhost` |
| Port | `5433` |
| Maintenance database | `chronus_test` |
| Username | `chronus_admin` |
| Password | Valor definido em `db/.env` |
| SSL | Desabilitado no ambiente local |

No pgAdmin 4, registre um servidor com esses parâmetros. Depois de conectar, navegue por **Databases → chronus_test → Schemas**.

Para usar o terminal:

```bash
docker exec -it chronus-postgres-test psql -U chronus_admin -d chronus_test
```

### 4.2. A partir do n8n

O n8n está na mesma rede Docker. Nesse caso, a conexão é feita pela porta interna do PostgreSQL, não pela porta publicada no host:

| Campo | Valor |
|---|---|
| Host | `chronus-postgres` |
| Port | `5432` |
| Database | `chronus_test` |
| User | `chronus_admin` |
| Password | Valor definido em `db/.env` |
| SSL | Desabilitado no ambiente local |

O nome do container `chronus-postgres-test` também pode resolver dentro da rede Docker; o alias explícito configurado no Compose é `chronus-postgres`.

Não coloque senhas em nodes, arquivos versionados ou documentação. Armazene-as nas credenciais do n8n.

## 5. Estrutura de diretórios e ordem de aplicação

Os scripts SQL ficam em `db/migrations/`. A base do schema e as funções de produção devem ser aplicadas nesta ordem:

1. `001_create_memory_tables.sql` — cria as tabelas e índices do schema `public`.
2. `002_create_read_function` — cria o schema `private` e a função de leitura.
3. `003_create_write_function` — cria a função de escrita.

Confira os nomes exatos dos arquivos no diretório `db/migrations/`; alguns scripts de função podem estar versionados sem a extensão `.sql`. Além das três etapas-base, o repositório contém funções auxiliares de teste: `qry_test_read_agent_memory()` e `qry_test_write_agent_memory(p_data jsonb)`. Os arquivos de teste possuem prefixo numérico `004` próprio; como há dois scripts com esse prefixo, aplique-os como scripts auxiliares identificados pelo nome, e não como uma sequência de migração numerada única.

### Aplicar pelo pgAdmin 4

1. Selecione o banco `chronus_test`.
2. Abra **Tools → Query Tool**.
3. Abra o arquivo `001_create_memory_tables.sql` e execute-o.
4. Repita com `002_create_read_function` e depois `003_create_write_function`.
5. Atualize o navegador de objetos para visualizar os schemas, tabelas e funções.

### Aplicar pelo terminal

A partir da raiz do repositório, com o container em execução:

```bash
docker exec -i chronus-postgres-test psql -v ON_ERROR_STOP=1 -U chronus_admin -d chronus_test < db/migrations/001_create_memory_tables.sql
docker exec -i chronus-postgres-test psql -v ON_ERROR_STOP=1 -U chronus_admin -d chronus_test < db/migrations/002_create_read_function
docker exec -i chronus-postgres-test psql -v ON_ERROR_STOP=1 -U chronus_admin -d chronus_test < db/migrations/003_create_write_function
```

A opção `ON_ERROR_STOP=1` interrompe a execução quando um script encontra um erro.\n\n### Funções auxiliares de teste\n\n- `private.qry_test_read_agent_memory()` fornece um retorno sintético para testar o caminho de leitura.\n- `private.qry_test_write_agent_memory(p_data jsonb)` executa a função de escrita dentro de uma subtransação e provoca rollback deliberadamente, retornando a indicação `rolled_back`. Ela permite validar o processamento sem manter alterações nas tabelas.\n\nEssas funções são auxiliares e não substituem as funções normais `qry_read_agent_memory()` e `qry_write_agent_memory()`. No `Chronus - Test.json`, existem nós para ambas as modalidades; confira as conexões do workflow para distinguir os nós que participam do caminho principal dos nós de teste isolado.

## 6. Modelo relacional

As tabelas ficam no schema `public`.

### `public.weekly_logs`

Armazena um checkpoint por período semanal: intervalo analisado, resumo (`resume`) e plano de ação (`action_plan`).

- Chave primária: `id`.
- Restrição única: `(week_start, week_end)`, impedindo duplicar o mesmo período.
- Validação: `week_end >= week_start`.

### `public.gaps`

Catálogo canônico de lacunas ou padrões de dificuldade.

- `keyword` é única e deve ser normalizada em `snake_case`.
- `summary_when` acumula contextos em que o padrão apareceu.
- `occurrences` contabiliza em quantas semanas distintas a lacuna foi registrada.
- `last_week_end` indica a semana mais recente em que apareceu.

### `public.weekly_gaps`

Relaciona uma lacuna a uma semana específica.

- `weekly_log_id` referencia `weekly_logs.id`.
- `gap_id` referencia `gaps.id`.
- Guarda contexto daquela semana em `when_it_happened`.
- `is_closed` indica se a lacuna foi superada; `closing_action` registra a ação que contribuiu para fechá-la.
- Restrição única `(weekly_log_id, gap_id)`: a mesma lacuna aparece no máximo uma vez por semana.

### `public.user_traits`

Mantém o histórico de características comportamentais aprendidas.

- `trait_key` identifica o tema.
- `description` contém a descrição da característica.
- `is_active` identifica se a versão continua válida.
- Ao encerrar uma versão, `ended_at` e `end_reason` registram quando e por que ela deixou de ser ativa.
- O histórico é preservado; versões antigas não são apagadas pela função de escrita.

### Relacionamentos

O diagrama entidade-relacionamento também está disponível no arquivo Mermaid do repositório: [`mermaid/memory-er.mmd`](../mermaid/memory-er.mmd).

```mermaid
erDiagram
    WEEKLY_LOGS ||--o{ WEEKLY_GAPS : registra
    GAPS ||--o{ WEEKLY_GAPS : aparece_em

    WEEKLY_LOGS {
        bigint id PK
        date week_start
        date week_end
        text resume
        text action_plan
    }

    GAPS {
        bigint id PK
        text keyword UK
        text summary_when
        integer occurrences
        date last_week_end
    }

    WEEKLY_GAPS {
        bigint id PK
        bigint weekly_log_id FK
        bigint gap_id FK
        text when_it_happened
        boolean is_closed
        text closing_action
    }

    USER_TRAITS {
        bigint id PK
        text trait_key
        text description
        boolean is_active
        timestamptz learned_at
        timestamptz ended_at
        text end_reason
    }
```

Índices adicionais são criados para ordenar semanas, consultar lacunas recorrentes, localizar relacionamentos semanais e filtrar/ordenar características.

## 7. Funções SQL da memória

As funções ficam no schema `private`. O schema organiza as rotinas internas; sua existência, por si só, não substitui a configuração de privilégios do PostgreSQL.

### `private.qry_read_agent_memory()`

Função SQL estável que retorna **um único valor JSONB** com três propriedades:

- `recent_weeks`: até as duas semanas mais recentes, incluindo suas lacunas.
- `top_gaps`: até dez lacunas ordenadas por recorrência e pela semana mais recente.
- `active_traits`: características com `is_active = true`, ordenadas pela data de aprendizado.

Quando o banco ainda não contém registros, as três propriedades retornam arrays vazios (`[]`).

Execução:

```sql
SELECT private.qry_read_agent_memory();
```

### `private.qry_write_agent_memory(p_data jsonb)`

Função PL/pgSQL que recebe um objeto JSONB e persiste o checkpoint semanal, as lacunas e as características.

Payload esperado:

```json
{
  "week_start": "2026-12-07",
  "week_end": "2026-12-13",
  "resume": "Resumo objetivo da semana.",
  "action_plan": "Plano de ação para a próxima semana.",
  "week_gaps": [
    {
      "keyword": "distracao_tarde",
      "when_it_happened": "Distrações durante o período da tarde.",
      "is_closed": false,
      "closing_action": null
    }
  ],
  "traits": [
    {
      "trait_key": "foco_manha",
      "description": "Maior concentração no período da manhã.",
      "is_active": true,
      "end_reason": null
    }
  ]
}
```

Regras relevantes implementadas:

1. Cria ou atualiza `weekly_logs` usando o período semanal como chave de conflito.
2. Normaliza `keyword` e `trait_key` com remoção de espaços e conversão para minúsculas.
3. Cria o catálogo da lacuna se ainda não existir.
4. Cria a relação em `weekly_gaps`; a recorrência em `gaps.occurrences` é incrementada somente quando a relação semana/lacuna é nova. Reexecutar o mesmo período atualiza os detalhes da relação sem contar outra ocorrência.
5. Atualiza o contexto consolidado da lacuna e a semana mais recente.
6. Ao receber uma característica ativa com descrição diferente, encerra a versão anterior e insere a nova versão.
7. Ao receber `is_active = false`, encerra a característica ativa correspondente sem apagar o histórico.

O retorno é uma linha com quatro colunas:

| Coluna | Significado |
|---|---|
| `weekly_log_id` | ID do registro semanal persistido |
| `weekly_gaps_saved` | Quantidade de itens de lacuna processados |
| `traits_deactivated` | Quantidade de versões de características encerradas |
| `traits_inserted` | Quantidade de novas características ativas inseridas |

## 8. Consultas de inspeção e validação

### Confirmar conexão

```sql
SELECT
    current_database() AS database_name,
    current_user AS connected_user,
    version() AS postgres_version;
```

### Listar tabelas do Chronus

```sql
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN ('weekly_logs', 'gaps', 'weekly_gaps', 'user_traits')
ORDER BY table_name;
```

### Inspecionar semanas

```sql
SELECT id, week_start, week_end, resume, action_plan, created_at
FROM public.weekly_logs
ORDER BY week_end DESC;
```

### Inspecionar lacunas e suas semanas

```sql
SELECT
    wl.week_start,
    wl.week_end,
    g.keyword,
    wg.when_it_happened,
    wg.is_closed,
    wg.closing_action,
    g.occurrences
FROM public.weekly_gaps AS wg
JOIN public.weekly_logs AS wl ON wl.id = wg.weekly_log_id
JOIN public.gaps AS g ON g.id = wg.gap_id
ORDER BY wl.week_end DESC, g.keyword;
```

### Inspecionar características

```sql
SELECT
    trait_key,
    description,
    is_active,
    learned_at,
    ended_at,
    end_reason
FROM public.user_traits
ORDER BY learned_at DESC;
```

### Validar a função de leitura

```sql
SELECT private.qry_read_agent_memory();
```

### Testar a escrita sem manter os dados

A chamada abaixo executa a função dentro de uma transação e reverte as alterações ao final. Pode ser usada para validar a função sem deixar o registro de teste persistido:

```sql
BEGIN;

SELECT *
FROM private.qry_write_agent_memory(
    '{
      "week_start": "2026-01-04",
      "week_end": "2026-01-10",
      "resume": "Teste técnico da persistência de memória.",
      "action_plan": "Registro temporário usado apenas para validação.",
      "week_gaps": [
        {
          "keyword": "teste_persistencia_chronus",
          "when_it_happened": "Registro temporário para teste.",
          "is_closed": false,
          "closing_action": null
        }
      ],
      "traits": [
        {
          "trait_key": "teste_persistencia_chronus",
          "description": "Característica temporária usada apenas no teste.",
          "is_active": true,
          "end_reason": null
        }
      ]
    }'::jsonb
);

ROLLBACK;
```

Confirme que a transação terminou com `ROLLBACK`. Não substitua por `COMMIT` se a intenção for apenas testar.

## 9. Integração com n8n: parâmetros de conexão

O n8n acessa o serviço pela rede Docker compartilhada, usando a porta interna `5432`. A conexão do pgAdmin no computador usa a porta publicada `5433`.

A leitura pode ser chamada pelo nó PostgreSQL com:

```sql
SELECT private.qry_read_agent_memory();
```

A escrita deve passar o payload como parâmetro JSONB, evitando interpolar conteúdo dinâmico diretamente no SQL:

```sql
SELECT *
FROM private.qry_write_agent_memory($1::jsonb);
```

O parâmetro deve ser enviado como JSON serializado. As datas `week_start` e `week_end` são responsabilidade do workflow/determinismo do n8n, e não devem ser inferidas pelo modelo.

> No workflow de teste exportado, o caminho conectado de memória inclui nós PostgreSQL de leitura e escrita. Há também nós específicos para funções de teste/rollback; a presença desses nós no JSON não significa que estejam conectados ao caminho principal. O workflow de produção possui seus próprios nós de leitura e escrita.

## 10. Segurança e limites do ambiente

- `db/.env` contém credenciais locais e não deve ser commitado.
- `db/.env.example` é apenas um modelo; substitua o valor ilustrativo da senha antes de iniciar o serviço.
- A porta `5433` é publicada no host para desenvolvimento. Não exponha esse banco diretamente à internet.
- O usuário `chronus_admin` é uma credencial de desenvolvimento. Para produção, avalie um usuário com privilégios mínimos necessários.
- O schema `private` não garante isolamento de acesso sem `GRANT`/revogação de privilégios apropriados.
- Faça backup do volume se os dados de teste forem importantes.
- Não use `docker compose down -v` sem entender que isso remove os dados persistidos.

## 11. Arquivos relacionados

| Caminho | Responsabilidade |
|---|---|
| `db/docker-compose.yml` | Serviço PostgreSQL, volume, healthcheck, porta e rede |
| `db/.env.example` | Modelo das variáveis de ambiente |
| `db/migrations/001_create_memory_tables.sql` | Tabelas e índices |
| `db/migrations/002_create_read_function` | Função de leitura da memória |
| `db/migrations/003_create_write_function` | Função de escrita da memória |
| `docs/estrutura-dados-queries.md` | Contratos de payload e retorno das queries |
| `docs/memoria.md` | Arquitetura conceitual e decisões de memória |
| `docs/fluxo-geral.md` | Integração da memória no fluxo geral do Chronus |
