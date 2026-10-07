[CmdletBinding()]
param(
    [string]$VivadoBin = $env:AER_VIVADO_BIN
)

$ErrorActionPreference = 'Stop'

$regressions = @(
    'run_flat_compare_xsim.ps1',
    'run_v1_fifo_xsim.ps1',
    'run_v2_codec_xsim.ps1',
    'run_rx_malformed_xsim.ps1',
    'run_integrated_compare_xsim.ps1'
)

foreach ($regression in $regressions) {
    $scriptPath = Join-Path $PSScriptRoot $regression
    if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
        throw "Regression script not found: $scriptPath"
    }

    Write-Host "Running $regression"
    if ($VivadoBin) {
        & $scriptPath -VivadoBin $VivadoBin
    } else {
        & $scriptPath
    }

    if ($LASTEXITCODE -ne 0) {
        throw "$regression failed with exit code $LASTEXITCODE"
    }
}

Write-Host "AER_FINAL_XSIM_PASS cases=$($regressions.Count)"

