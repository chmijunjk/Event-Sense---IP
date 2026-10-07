[CmdletBinding()]
param(
    [string]$VivadoBin = $env:AER_VIVADO_BIN
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $projectRoot 'build\xsim\v1_fifo'
$reportDir = Join-Path $projectRoot 'reports'
$transcript = Join-Path $reportDir 'v1_fifo_xsim.log'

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
        throw "Vivado simulator tool not found: $tool"
    }
}

$rtlSources = @(
    (Join-Path $projectRoot 'rtl\aer_flat_core.v'),
    (Join-Path $projectRoot 'rtl\aer_event_fifo.v'),
    (Join-Path $projectRoot 'rtl\aer_v1_fifo_top.v')
)
$tbSource = Join-Path $projectRoot 'tb\tb_aer_v1_fifo.sv'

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
        [Parameter(Mandatory)] [string]$Tool,
        [Parameter(Mandatory)] [string[]]$Arguments
    )

    & $Tool @Arguments 2>&1 | Tee-Object -FilePath $transcript -Append
    if ($LASTEXITCODE -ne 0) {
        throw "$(Split-Path -Leaf $Tool) failed with exit code $LASTEXITCODE. See $transcript"
    }
}

Push-Location $buildDir
try {
    Invoke-XSimTool -Tool $xvlog -Arguments (@('--nolog') + $rtlSources)
    Invoke-XSimTool -Tool $xvlog -Arguments @('--sv', '--nolog', $tbSource)
    foreach ($depth in @(1, 3, 4)) {
        $snapshot = "tb_aer_v1_fifo_d${depth}_sim"
        # xelab.bat passes through cmd.exe; literal quotes preserve the
        # PARAMETER=VALUE token instead of splitting it at '='.
        $genericOverride = '"' + "FIFO_DEPTH=$depth" + '"'
        Invoke-XSimTool -Tool $xelab -Arguments @(
            '--nolog',
            'tb_aer_v1_fifo',
            '--generic_top',
            $genericOverride,
            '-s',
            $snapshot
        )
        Invoke-XSimTool -Tool $xsim -Arguments @('--nolog', $snapshot, '-runall')
    }
}
finally {
    Pop-Location
}

foreach ($depth in @(1, 3, 4)) {
    $depthMarker = "AER_V1_FIFO_PASS depth=$depth "
    $depthPassCount = @(Select-String -LiteralPath $transcript -SimpleMatch $depthMarker).Count
    if ($depthPassCount -ne 1) {
        throw "Expected one '$depthMarker' marker, found $depthPassCount. See $transcript"
    }
}

Write-Host "AER V1 FIFO simulation passed. Transcript: $transcript"
