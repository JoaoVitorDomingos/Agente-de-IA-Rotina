# Scripts de gerenciamento do n8n

Este documento descreve os scripts PowerShell disponíveis em `scripts/`. Eles controlam o ciclo de vida do container Docker que executa o n8n; não substituem nem alteram o fluxo de automação documentado em [Fluxo Geral](./fluxo-geral.md).

## Visão geral

| Script | Finalidade | Comportamento principal |
|---|---|---|
| `start-n8n.ps1` | Iniciar o n8n | Verifica o Docker Engine e inicia o container existente `n8n-docker`, se necessário. |
| `stop-n8n.ps1` | Parar o n8n | Para o container `n8n-docker`, somente se estiver em execução. |
| `weekly-n8n.ps1` | Executar uma janela temporária do n8n | Aguarda o Docker, inicia o container se estiver parado, mantém-no ativo por uma hora e tenta pará-lo ao final. |

## Pré-requisitos

- Windows com PowerShell.
- Docker instalado e acessível pelo comando `docker`.
- Docker Engine em execução (por exemplo, pelo Docker Desktop).
- Container Docker já criado com o nome exato `n8n-docker`.

Os scripts não criam o container, não instalam o Docker e não configuram o n8n. Eles operam sobre o container existente.

## `start-n8n.ps1`

### Objetivo

Iniciar o container existente do n8n sem executar uma segunda inicialização quando ele já estiver ativo.

### Etapas

1. Configura `$ErrorActionPreference = "Stop"` para interromper a execução diante de erros do PowerShell.
2. Define `n8n-docker` como nome do container.
3. Executa `docker info` para verificar a disponibilidade do Docker Engine.
4. Consulta o estado do container com `docker inspect`.
5. Se o container não existir, interrompe com uma mensagem de erro.
6. Se já estiver em execução, informa isso e encerra com código de saída zero.
7. Caso esteja parado, executa `docker start n8n-docker`.
8. Verifica o código de saída do comando e informa sucesso ou falha.

### Saídas e erros relevantes

- Sucesso: `n8n iniciado com sucesso.`
- Já ativo: `O n8n já está em execução.`
- Docker indisponível: solicita verificar se o Docker Desktop está iniciado.
- Container ausente ou falha no `docker start`: lança uma exceção.

## `stop-n8n.ps1`

### Objetivo

Parar o container `n8n-docker` de forma idempotente: se ele já estiver parado, o script apenas informa a situação.

### Etapas

1. Define o nome do container e a política de erro.
2. Consulta o estado usando `docker inspect`.
3. Se o container não existir, interrompe com uma mensagem de erro.
4. Se o estado não for `running`, informa que o n8n já está parado e encerra com código zero.
5. Se estiver em execução, executa `docker stop n8n-docker`.
6. Verifica o código de saída e informa sucesso ou falha.

### Saídas e erros relevantes

- Sucesso: `n8n parado com sucesso.`
- Já parado: `O n8n já está parado.`
- Container ausente ou falha no `docker stop`: lança uma exceção.

## `weekly-n8n.ps1`

### Objetivo

Executar uma janela controlada de uma hora do n8n. Apesar do nome, o script não configura sozinho uma recorrência semanal: cada execução realiza apenas um ciclo. O agendamento recorrente, se desejado, deve ser configurado externamente.

### Parâmetros internos

| Variável | Valor | Descrição |
|---|---:|---|
| `$ContainerName` | `n8n-docker` | Nome do container controlado. |
| `$DockerWaitLimitSeconds` | `600` | Limite de espera pelo Docker Engine (10 minutos). |
| `$CheckIntervalSeconds` | `10` | Intervalo entre verificações do Docker. |
| `$RunDurationSeconds` | `3600` | Tempo de execução do n8n (1 hora). |

Esses valores estão definidos no próprio arquivo; o script não recebe parâmetros de linha de comando.

### Etapas

1. Tenta executar `docker info` repetidamente, aguardando 10 segundos entre verificações, até o limite configurado.
2. Se o Docker Engine não ficar disponível dentro do limite, lança uma exceção.
3. Verifica a existência do container `n8n-docker`. Se não existir, encerra sem criar outro container.
4. Se o container já estiver em execução, informa que nenhuma alteração será feita e encerra. Nesse caso, não inicia uma nova contagem de uma hora e não para o container.
5. Se estiver parado, executa `docker start n8n-docker`.
6. Aguarda 3.600 segundos (uma hora).
7. Consulta novamente o estado do container.
8. Se ainda estiver em execução, executa `docker stop n8n-docker`; se já estiver parado, apenas informa isso.

### Comportamento importante

O script só para o container ao final quando foi ele quem iniciou o container nessa execução. Se o n8n já estava ativo antes do início do script, ele preserva esse estado e não interfere na execução manual ou iniciada por outro processo.

Se o container deixar de existir ou não puder ser consultado durante a verificação final, o script lança uma exceção. Uma falha no comando de parada também gera uma exceção.

## Como executar

Abra o PowerShell na raiz do repositório e execute o script desejado:

```powershell
.\scripts\start-n8n.ps1
.\scripts\stop-n8n.ps1
.\scripts\weekly-n8n.ps1
```

Se a política de execução do PowerShell bloquear scripts, ajuste-a conforme as políticas de segurança da sua máquina e organização. Não altere a política global sem necessidade.

## Relação com o fluxo Chronus

Os scripts controlam a disponibilidade do serviço n8n no Docker. O fluxo de automação que consulta os databases do Notion, trata os dados, executa a análise pelo agente Chronus, gera o PDF e entrega o relatório pelo Telegram está descrito separadamente em [docs/fluxo-geral.md](./fluxo-geral.md).

## Manutenção

- Se o nome do container mudar, atualize `$ContainerName` nos três scripts.
- Se a duração ou a janela de espera mudar, revise as variáveis no início de `weekly-n8n.ps1`.
- Preserve as verificações de estado para evitar iniciar ou parar desnecessariamente um container.
- Ao alterar um script, atualize esta documentação para manter o comportamento descrito alinhado ao código.
