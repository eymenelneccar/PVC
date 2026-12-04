$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent

function Invoke-Checked([string]$Command, [string[]]$Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE" }
}

Push-Location $projectRoot
try {
    Invoke-Checked dart @('format', '--output=none', '--set-exit-if-changed', 'apps/pvc_diamond/lib', 'apps/pvc_diamond/test', 'packages/pvc_engine/lib', 'packages/pvc_engine/test')
    Push-Location packages/pvc_engine
    try {
        Invoke-Checked dart @('pub', 'get')
        Invoke-Checked dart @('analyze')
        Invoke-Checked dart @('test')
    } finally { Pop-Location }
    Push-Location apps/pvc_diamond
    try {
        Invoke-Checked flutter @('pub', 'get')
        Invoke-Checked flutter @('analyze')
        Invoke-Checked flutter @('test')
    } finally { Pop-Location }
} finally { Pop-Location }
