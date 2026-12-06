# 停止项目二相关服务：8000（项目一）/ 8100（后端）/ 5173（前端）
# 只停止占用端口的 python / node 进程，其他程序占用时跳过并提示。
$ports = @(8000, 8100, 5173)

foreach ($port in $ports) {
    $conn = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
    if (-not $conn) {
        Write-Host "[skip] $port 未在监听"
        continue
    }
    $proc = Get-Process -Id $conn.OwningProcess -ErrorAction SilentlyContinue
    if (-not $proc) {
        Write-Host "[skip] $port 的进程已退出"
        continue
    }
    if ($proc.ProcessName -in @('python', 'node')) {
        Stop-Process -Id $proc.Id -Force
        Write-Host "[stop] $port -> $($proc.ProcessName) (PID $($proc.Id))"
    } else {
        Write-Warning "[skip] $port 被 $($proc.ProcessName) 占用，未自动停止"
    }
}

Write-Host '完成。'
