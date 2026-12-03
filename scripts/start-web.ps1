param([ValidateRange(1024, 65535)][int]$Port = 8000)
$ErrorActionPreference = 'Stop'
$workspaceRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $workspaceRoot
$alreadyRunning = $false
try {
    $page = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/web/" -UseBasicParsing -TimeoutSec 3
    $alreadyRunning = $page.StatusCode -eq 200 -and $page.Content.Contains('/web/assets/app.js')
} catch { }
if ($alreadyRunning) {
    Write-Host "Web dang chay: http://127.0.0.1:$Port/web/"
    Write-Host 'Mo dia chi tren bang Chrome hoac Edge. Khong can chay them Backend.'
    exit 0
}
$probe = New-Object System.Net.Sockets.TcpClient
$portInUse = $false
try {
    $probe.Connect('127.0.0.1', $Port)
    $portInUse = $true
} catch { } finally { $probe.Dispose() }
if ($portInUse) {
    throw "Cong $Port dang duoc su dung nhung chua phuc vu web moi. Dung Backend cu bang Ctrl+C trong terminal dang chay, sau do chay lai script."
}
Write-Host "Mo trong trinh duyet: http://127.0.0.1:$Port/web/"
& (Join-Path $PSScriptRoot 'start-server.ps1') -Port $Port
