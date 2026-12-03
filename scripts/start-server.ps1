param(
    [ValidateSet('127.0.0.1', '0.0.0.0')][string]$BindAddress = '127.0.0.1',
    [ValidateRange(1024, 65535)][int]$Port = 8000
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $projectRoot
$serverPython = Join-Path $projectRoot 'Backend\.venv\Scripts\python.exe'
if (-not (Test-Path -LiteralPath $serverPython)) {
    throw 'Chay python -m venv Backend/.venv va Backend\.venv\Scripts\python -m pip install -r Backend/requirements.txt truoc.'
}
& $serverPython Backend/ensure_mysql.py
if ($LASTEXITCODE -ne 0) { throw 'Khong ket noi duoc MySQL. Kiem tra Backend/.env.' }
& $serverPython Backend/app.py serve --host $BindAddress --port $Port
if ($LASTEXITCODE -ne 0) { throw 'May chu da dung do loi. Xem thong bao phia tren.' }
