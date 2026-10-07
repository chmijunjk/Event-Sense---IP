[CmdletBinding()]
param(
    [string]$VivadoBin = $env:AER_VIVADO_BIN
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $projectRoot 'build\xsim\integrated_compare'
$reportDir = Join-Path $projectRoot 'reports'
$transcript = Join-Path $reportDir 'integrated_compare_xsim.log'

$resolvedProjectRoot = [IO.Path]::GetFullPath($projectRoot).TrimEnd([IO.Path]::DirectorySeparatorChar)
$resolvedBuildDir = [IO.Path]::GetFullPath($buildDir)
$expectedBuildPrefix = $resolvedProjectRoot + [IO.Path]::DirectorySeparatorChar
if (-not $resolvedBuildDir.StartsWith($expectedBuildPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to clean build directory outside the project: $resolvedBuildDir"
}

if (-not $VivadoBin) {
    $VivadoBin = 'C:\AMDDesignTools\2026.1\Vivado\bin'
}

$xvlog = Join-Path $VivadoBin 'xvlog.bat'
$xelab = Join-Path $VivadoBin 'xelab.bat'
$xsim = Join-Path $VivadoBin 'xsim.bat'

foreach ($tool in @($xvlog, $xelab, $xsim)) {
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
        throw "Vivado simulator tool not found: $tool. Set AER_VIVADO_BIN to the Vivado bin directory."
    }
}

$rtlSources = @(
    (Join-Path $projectRoot 'rtl\aer_row_batcher.v'),
    (Join-Path $projectRoot 'rtl\aer_flat_burst_tx.v'),
    (Join-Path $projectRoot 'rtl\aer_frame_tx.v'),
    (Join-Path $projectRoot 'rtl\aer_frame_rx.v'),
    (Join-Path $projectRoot 'rtl\aer_v1_row_top.v'),
    (Join-Path $projectRoot 'rtl\aer_v2_top.v')
)
$tbSource = Join-Path $projectRoot 'tb\tb_aer_integrated_compare.sv'

foreach ($source in @($rtlSources + $tbSource)) {
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Required source file not found: $source"
    }
}

if (Test-Path -LiteralPath $resolvedBuildDir -PathType Container) {
    Remove-Item -LiteralPath $resolvedBuildDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $resolvedBuildDir, $reportDir | Out-Null
Remove-Item -LiteralPath $transcript -Force -ErrorAction SilentlyContinue

function Invoke-XSimTool {
    param(
        [Parameter(Mandatory)]
        [string]$Tool,

        [Parameter(Mandatory)]
        [string[]]$Arguments
    )

    & $Tool @Arguments 2>&1 | Tee-Object -FilePath $transcript -Append
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $Tool) failed with exit code $LASTEXITCODE. See $transcript"
    }
}

Push-Location $resolvedBuildDir
try {
    Invoke-XSimTool -Tool $xvlog -Arguments (@('--nolog') + $rtlSources)
    Invoke-XSimTool -Tool $xvlog -Arguments @('--sv', '--nolog', $tbSource)
    Invoke-XSimTool -Tool $xelab -Arguments @(
        '--nolog',
        'tb_aer_integrated_compare',
        '-s',
        'tb_aer_integrated_compare_sim'
    )
    Invoke-XSimTool -Tool $xsim -Arguments @(
        '--nolog',
        'tb_aer_integrated_compare_sim',
        '-runall'
    )
}
finally {
    Pop-Location
}

if (-not (Select-String -LiteralPath $transcript -SimpleMatch 'AER_INTEGRATED_COMPARE_PASS' -Quiet)) {
    throw "Simulation ended without the PASS marker. See $transcript"
}

Write-Host "AER integrated V1-row/V2 comparison passed. Transcript: $transcript"
