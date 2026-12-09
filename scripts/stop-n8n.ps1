$ErrorActionPreference = "Stop"
$ContainerName = "n8n-docker"

$state = docker inspect -f '{{.State.Status}}' $ContainerName 2>$null

if ($LASTEXITCODE -ne 0) {
    throw "Container '$ContainerName' não encontrado."
}

if ($state -ne "running") {
    Write-Host "O n8n já está parado."
    exit 0
}

docker stop $ContainerName

if ($LASTEXITCODE -ne 0) {
    throw "Falha ao parar o n8n."
}

Write-Host "n8n parado com sucesso."