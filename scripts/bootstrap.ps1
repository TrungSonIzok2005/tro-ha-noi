$ErrorActionPreference = 'Stop'
$workspaceRoot = Split-Path -Parent $PSScriptRoot
$projectRoot = Join-Path $workspaceRoot 'Frontend'
Set-Location -LiteralPath $projectRoot
$localFlutterBin = Join-Path $workspaceRoot '.tools\flutter\bin'
if (Test-Path -LiteralPath (Join-Path $localFlutterBin 'flutter.bat')) {
    $env:Path = "$localFlutterBin;$env:Path"
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Chua co Flutter trong PATH. Cai Flutter stable 3.35+ va chay lai script.'
}
# Generate platform wrappers separately so application source is never overwritten.
$missingPlatforms = @('android', 'ios') | Where-Object { -not (Test-Path -LiteralPath (Join-Path $projectRoot $_)) }
if ($missingPlatforms) {
    $staging = Join-Path $projectRoot ('.platform-' + [guid]::NewGuid().ToString('N'))
    flutter create --platforms=android,ios --project-name=tro_hanoi --org=vn.trohanoi --empty $staging
    if ($LASTEXITCODE -ne 0) { throw 'Khong tao duoc Flutter platform wrappers.' }
    foreach ($platform in $missingPlatforms) {
        Copy-Item -LiteralPath (Join-Path $staging $platform) -Destination (Join-Path $projectRoot $platform) -Recurse
    }
}
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Khong cai duoc dependencies.' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'Phan tich ma nguon that bai.' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'Kiem thu that bai.' }
Write-Host 'San sang. Chay flutter devices, sau do flutter run. Thu muc .platform-* la ma khung duoc sinh.'
