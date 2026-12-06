# 一键启动三个服务（幂等：已在运行的端口会跳过）
#   项目一 rag-agent-kb   http://127.0.0.1:8000
#   项目二后端            http://127.0.0.1:8100
#   项目二前端            http://127.0.0.1:5173
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$projectRoot = Split-Path -Parent $root
$backend = Join-Path $root 'backend'
$frontend = Join-Path $root 'frontend'
$kb = Join-Path $projectRoot 'rag-agent-kb'

function Test-Port([int]$port) {
    try {
        return [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction Stop)
    } catch {
        return $false
    }
}

function Wait-Health([string]$url, [int]$seconds = 60) {
    for ($i = 0; $i -lt $seconds; $i++) {
        try {
            $resp = Invoke-RestMethod $url -TimeoutSec 8
            if ($resp.status -eq 'ok') { return $true }
        } catch {
            # 服务还没起来，继续等
        }
        Start-Sleep -Seconds 1
    }
    return $false
}

if (Test-Port 8000) {
    Write-Host '[skip] 项目一已在 8000 运行'
} else {
    Write-Host '[start] 项目一 rag-agent-kb -> 8000'
    Start-Process python -ArgumentList '-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8000' -WorkingDirectory $kb -WindowStyle Hidden
}

if (Test-Port 8100) {
    Write-Host '[skip] 后端已在 8100 运行'
} else {
    Write-Host '[start] 项目二后端 -> 8100'
    Start-Process python -ArgumentList '-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8100' -WorkingDirectory $backend -WindowStyle Hidden
    Start-Sleep -Seconds 2
}

if (Test-Port 5173) {
    Write-Host '[skip] 前端已在 5173 运行'
} else {
    Write-Host '[start] 项目二前端 -> 5173'
    Start-Process node -ArgumentList 'node_modules\vite\bin\vite.js', '--host', '127.0.0.1' -WorkingDirectory $frontend -WindowStyle Hidden
    Start-Sleep -Seconds 2
}

$kbOk = Wait-Health 'http://127.0.0.1:8000/health'
$apiOk = Wait-Health 'http://127.0.0.1:8100/api/health'
$webOk = $false
try { $webOk = (Invoke-WebRequest 'http://127.0.0.1:5173' -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200 } catch { }

Write-Host ''
Write-Host ("项目一  8000  {0}" -f $(if ($kbOk) { 'OK' } else { 'FAIL' }))
Write-Host ("后端    8100  {0}" -f $(if ($apiOk) { 'OK' } else { 'FAIL' }))
Write-Host ("前端    5173  {0}" -f $(if ($webOk) { 'OK' } else { 'FAIL' }))
Write-Host ''
Write-Host '打开 http://127.0.0.1:5173 开始使用；停止服务运行 scripts\stop_all.ps1'

if (-not ($kbOk -and $apiOk -and $webOk)) { exit 1 }
