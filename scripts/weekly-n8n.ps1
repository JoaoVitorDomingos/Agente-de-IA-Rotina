$ErrorActionPreference = "Stop"

$ContainerName = "n8n-docker"
$DockerWaitLimitSeconds = 600
$CheckIntervalSeconds = 10
$RunDurationSeconds = 3600

# Aguarda o Docker Engine ficar disponível
$elapsed = 0

while ($elapsed -lt $DockerWaitLimitSeconds) {
    docker info *> $null

    if ($LASTEXITCODE -eq 0) {
        break
    }

    Start-Sleep -Seconds $CheckIntervalSeconds
    $elapsed += $CheckIntervalSeconds
}

if ($elapsed -ge $DockerWaitLimitSeconds) {
    throw "Docker Engine não ficou disponível dentro de 10 minutos."
}

# Verifica se o container existente está disponível
$state = docker inspect -f '{{.State.Status}}' $ContainerName 2>$null

if ($LASTEXITCODE -ne 0) {
    throw "Container '$ContainerName' não encontrado. Nenhum container novo será criado."
}

# Evita parar um container que já estava rodando manualmente
if ($state -eq "running") {
    Write-Host "O n8n já estava em execução. Nenhuma alteração será feita."
    exit 0
}

# Inicia o container existente
docker start $ContainerName

if ($LASTEXITCODE -ne 0) {
    throw "Falha ao iniciar o n8n."
}

Write-Host "n8n iniciado. Aguardando uma hora..."

# Aguarda uma hora
Start-Sleep -Seconds $RunDurationSeconds

# Verifica se ainda está em execução
$state = docker inspect -f '{{.State.Status}}' $ContainerName 2>$null

if ($LASTEXITCODE -ne 0) {
    throw "Não foi possível consultar o estado do container."
}

# Para o container
if ($state -eq "running") {
    docker stop $ContainerName

    if ($LASTEXITCODE -ne 0) {
        throw "Falha ao parar o n8n."
    }

    Write-Host "n8n parado após uma hora."
}
else {
    Write-Host "O n8n já estava parado."
}