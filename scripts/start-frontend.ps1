param([string]$Device = '')
$ErrorActionPreference = 'Stop'
$workspaceRoot = Split-Path -Parent $PSScriptRoot
$localFlutterBin = Join-Path $workspaceRoot '.tools\flutter\bin'
if (Test-Path -LiteralPath (Join-Path $localFlutterBin 'flutter.bat')) {
    $env:Path = "$localFlutterBin;$env:Path"
}
Set-Location -LiteralPath (Join-Path $workspaceRoot 'Frontend')
if ($Device) { flutter run -d $Device } else { flutter run }
if ($LASTEXITCODE -ne 0) { throw 'Khong chay duoc ung dung Flutter.' }
