$ErrorActionPreference = "Stop"
$ContainerName = "n8n-docker"

docker info *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Docker Engine indisponível. Verifique se o Docker Desktop está iniciado."
}

$state = docker inspect -f '{{.State.Status}}' $ContainerName 2>$null

if ($LASTEXITCODE -ne 0) {
    throw "Container '$ContainerName' não encontrado."
}

if ($state -eq "running") {
    Write-Host "O n8n já está em execução."
    exit 0
}

docker start $ContainerName

if ($LASTEXITCODE -ne 0) {
    throw "Falha ao iniciar o n8n."
}

Write-Host "n8n iniciado com sucesso."