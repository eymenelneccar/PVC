# Builds the PVC DIAMOND release files into dist\ (git-ignored):
#   1. checks: dart format, analyze and tests (app and engine);
#   2. Windows: flutter build windows, then the Inno Setup installer;
#   3. Android: flutter build apk --release (release key from
#      android\key.properties if present, otherwise the DEBUG key - said so);
#   4. prints the SHA-256 of every file in dist\.
# Usage (from any folder):  powershell -ExecutionPolicy Bypass -File scripts\build-release.ps1
# Options: -SkipChecks, -SkipWindows, -SkipApk, -Iscc <path to ISCC.exe>
param(
    [switch]$SkipChecks,
    [switch]$SkipWindows,
    [switch]$SkipApk,
    [string]$Iscc = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$app = Join-Path $projectRoot 'apps\pvc_diamond'
$engine = Join-Path $projectRoot 'packages\pvc_engine'
$dist = Join-Path $projectRoot 'dist'

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    Write-Host "> $Command $($Arguments -join ' ')"
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE" }
}

# The only version source: apps\pvc_diamond\pubspec.yaml, e.g. "version: 1.0.0+3".
$versionLine = Select-String -Path (Join-Path $app 'pubspec.yaml') -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$'
if (-not $versionLine) { throw 'pubspec.yaml has no "version: x.y.z+n" line' }
$versionName = $versionLine.Matches[0].Groups[1].Value
$buildNumber = $versionLine.Matches[0].Groups[2].Value
$fullVersion = "$versionName+$buildNumber"
Write-Host "PVC DIAMOND $versionName (build $buildNumber)"

New-Item -ItemType Directory -Force -Path $dist | Out-Null

if (-not $SkipChecks) {
    Push-Location $engine
    try {
        Invoke-Checked dart @('pub', 'get')
        Invoke-Checked dart @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test')
        Invoke-Checked dart @('analyze')
        Invoke-Checked dart @('test')
    } finally { Pop-Location }
    Push-Location $app
    try {
        Invoke-Checked flutter @('pub', 'get')
        Invoke-Checked dart @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test')
        Invoke-Checked flutter @('analyze', '--no-pub')
        Invoke-Checked flutter @('test', '--no-pub')
    } finally { Pop-Location }
}

if (-not $SkipWindows) {
    Push-Location $app
    try {
        Invoke-Checked flutter @('build', 'windows', '--release')
    } finally { Pop-Location }
    $buildDir = Join-Path $app 'build\windows\x64\runner\Release'
    if (-not (Test-Path (Join-Path $buildDir 'pvc_diamond.exe'))) { throw "No pvc_diamond.exe in $buildDir" }
    if (-not $Iscc) {
        $candidates = @(
            (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
            (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
            (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
        )
        $Iscc = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    }
    if (-not $Iscc) { throw 'Inno Setup 6 (ISCC.exe) not found. Install it from jrsoftware.org or pass -Iscc <path>.' }
    $iss = Join-Path $projectRoot 'installer\windows\pvc-diamond.iss'
    Invoke-Checked $Iscc @("/DAppVersion=$fullVersion", "/DBuildDir=$buildDir", "/O$dist", $iss)
}

if (-not $SkipApk) {
    $keyProperties = Join-Path $app 'android\key.properties'
    if (Test-Path $keyProperties) {
        Write-Host 'Android: signing with the release key from android\key.properties'
        $apkSuffix = ''
    } else {
        Write-Warning 'Android: android\key.properties not found - the APK is signed with the DEBUG key.'
        $apkSuffix = '-debug-signed'
    }
    Push-Location $app
    try {
        Invoke-Checked flutter @('build', 'apk', '--release')
    } finally { Pop-Location }
    $apk = Join-Path $app 'build\app\outputs\flutter-apk\app-release.apk'
    if (-not (Test-Path $apk)) { throw "No APK at $apk" }
    Copy-Item $apk (Join-Path $dist "pvc-diamond-$versionName-build$buildNumber$apkSuffix.apk") -Force
}

Write-Host ''
Write-Host "dist\ ($dist):"
Get-ChildItem $dist -File | Sort-Object Name | ForEach-Object {
    $hash = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host ("{0}  {1}  ({2:N0} bytes)" -f $hash, $_.Name, $_.Length)
}
