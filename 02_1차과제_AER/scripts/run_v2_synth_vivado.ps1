[CmdletBinding()]
param(
    [string]$VivadoBin = $env:AER_VIVADO_BIN
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$reportRoot = Join-Path $projectRoot 'reports\vivado'
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
$stageRoot = Join-Path $tempRoot 'aer_v2_vivado_smoke'
$resolvedStageRoot = [IO.Path]::GetFullPath($stageRoot)
$expectedStagePrefix = $tempRoot + [IO.Path]::DirectorySeparatorChar

if (-not $resolvedStageRoot.StartsWith($expectedStagePrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to use a staging directory outside the system temp directory: $resolvedStageRoot"
}

if (-not $VivadoBin) {
    $VivadoBin = 'C:\AMDDesignTools\2026.1\Vivado\bin'
}

$vivado = Join-Path $VivadoBin 'vivado.bat'
if (-not (Test-Path -LiteralPath $vivado -PathType Leaf)) {
    throw "Vivado not found: $vivado. Set AER_VIVADO_BIN to the Vivado bin directory."
}

if (Test-Path -LiteralPath $resolvedStageRoot -PathType Container) {
    Remove-Item -LiteralPath $resolvedStageRoot -Recurse -Force
}

$stageRtlDir = Join-Path $resolvedStageRoot 'rtl'
$stageScriptDir = Join-Path $resolvedStageRoot 'scripts'
$stageReportRoot = Join-Path $resolvedStageRoot 'reports\vivado'
New-Item -ItemType Directory -Force -Path @(
    $stageRtlDir,
    $stageScriptDir,
    $stageReportRoot,
    $reportRoot
) | Out-Null

# Vivado's Tcl file reader mishandles the apostrophe/non-ASCII characters in
# this repository's parent path. Stage only the required files under an ASCII
# temp path, then copy reports back into the repository.
Copy-Item -LiteralPath (Join-Path $projectRoot 'rtl\aer_frame_tx.v') -Destination $stageRtlDir
Copy-Item -LiteralPath (Join-Path $projectRoot 'rtl\aer_frame_rx.v') -Destination $stageRtlDir
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'synth_v2_codec_vivado.tcl') -Destination $stageScriptDir
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'v2_codec_smoke.xdc') -Destination $stageScriptDir

$scriptPath = Join-Path $stageScriptDir 'synth_v2_codec_vivado.tcl'

foreach ($top in @('aer_frame_tx', 'aer_frame_rx')) {
    $topReportDir = Join-Path $reportRoot $top
    $logPath = Join-Path $topReportDir 'vivado_batch.log'
    New-Item -ItemType Directory -Force -Path $topReportDir | Out-Null
    Remove-Item -LiteralPath $logPath -Force -ErrorAction SilentlyContinue

    & $vivado -mode batch -nojournal -nolog -source $scriptPath -tclargs $top 2>&1 |
        Tee-Object -FilePath $logPath

    if ($LASTEXITCODE -ne 0) {
        throw "Vivado synthesis failed for $top with exit code $LASTEXITCODE. See $logPath"
    }

    if (-not (Select-String -LiteralPath $logPath -SimpleMatch 'AER_V2_SYNTH_PASS' -Quiet)) {
        throw "Vivado synthesis for $top ended without the PASS marker. See $logPath"
    }

    $stagedTopReportDir = Join-Path $stageReportRoot $top
    Copy-Item -Path (Join-Path $stagedTopReportDir '*') -Destination $topReportDir -Force
}

Write-Host "AER V2 codec Vivado synthesis smoke tests passed. Reports: $reportRoot"
