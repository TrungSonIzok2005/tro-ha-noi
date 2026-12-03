param(
    [string]$ApiUrl = '',
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$workspaceRoot = Split-Path -Parent $PSScriptRoot
$frontend = Join-Path $workspaceRoot 'Frontend'
$problems = @()
$uri = $null
if (-not [Uri]::TryCreate($ApiUrl, [UriKind]::Absolute, [ref]$uri) -or
    $uri.Scheme -ne 'https' -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or
    $uri.Host -in @('localhost', '127.0.0.1', '10.0.2.2', '::1') -or $uri.Host.EndsWith('.test')) {
    $problems += 'Provide -ApiUrl with your public HTTPS API address.'
}
$propertiesPath = Join-Path $frontend 'android\key.properties'
if (-not (Test-Path -LiteralPath $propertiesPath)) {
    $problems += 'Missing Frontend/android/key.properties. See docs/PHAT_HANH.md.'
} else {
    $properties = @{}
    foreach ($line in Get-Content -LiteralPath $propertiesPath) {
        if ($line -match '^\s*(storeFile|storePassword|keyAlias|keyPassword)\s*=(.*)$') {
            $properties[$matches[1]] = $matches[2].Trim()
        }
    }
    foreach ($name in @('storeFile', 'storePassword', 'keyAlias', 'keyPassword')) {
        if (-not $properties[$name] -or $properties[$name] -match '^REPLACE_') {
            $problems += "Missing or placeholder signing setting: $name"
        }
    }
    if ($properties['storeFile']) {
        $keyPath = $properties['storeFile']
        if (-not [IO.Path]::IsPathRooted($keyPath)) { $keyPath = Join-Path $frontend "android\$keyPath" }
        if (-not (Test-Path -LiteralPath $keyPath -PathType Leaf)) { $problems += 'Upload keystore file not found.' }
    }
}
if ($problems.Count) {
    foreach ($problem in $problems) { Write-Host "[MISSING] $problem" }
    exit 1
}
if ($CheckOnly) {
    Write-Host 'Local build inputs present. Public API, signing validity and store readiness still require verification.'
    exit 0
}
$health = Invoke-RestMethod -Uri ($ApiUrl.TrimEnd('/') + '/health') -TimeoutSec 20
if ($health.status -ne 'ok' -or $health.database -notin @('mysql', 'tidb')) { throw 'API health check failed.' }
$localFlutter = Join-Path $workspaceRoot '.tools\flutter\bin\flutter.bat'
$flutter = if (Test-Path -LiteralPath $localFlutter) { $localFlutter } else { 'flutter' }
Push-Location -LiteralPath $frontend
try {
    & $flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Dependency resolution failed.' }
    & $flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'Analysis failed.' }
    & $flutter test
    if ($LASTEXITCODE -ne 0) { throw 'Tests failed.' }
    & $flutter build appbundle --release "--dart-define=API_URL=$($ApiUrl.TrimEnd('/'))"
    if ($LASTEXITCODE -ne 0) { throw 'Release build failed.' }
    Write-Host 'AAB: Frontend/build/app/outputs/bundle/release/app-release.aab'
} finally {
    Pop-Location
}
