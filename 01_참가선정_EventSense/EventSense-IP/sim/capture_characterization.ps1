[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Port,
    [ValidateRange(1, 1200)]
    [int]$Seconds = 70,
    [string]$OutputDirectory = ''
)

$ErrorActionPreference = 'Stop'
$scriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = Join-Path $scriptDirectory 'captures'
}

$baudRate = 115200
$sampleRateHz = 1000
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$rawPath = Join-Path $OutputDirectory "characterization_$stamp.bin"
$csvPath = Join-Path $OutputDirectory "characterization_$stamp.csv"

$raw = [System.Collections.Generic.List[byte]]::new()
$serial = [System.IO.Ports.SerialPort]::new($Port, $baudRate, 'None', 8, 'One')
$serial.ReadTimeout = 50
$buffer = [byte[]]::new(8192)
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

try {
    $serial.Open()
    $serial.DiscardInBuffer()
    Write-Host "CAPTURE_READY port=$Port seconds=$Seconds baud=$baudRate"
    Write-Host 'Keep the plate unloaded for 5 s, then perform the selected protocol.'

    while ($stopwatch.Elapsed.TotalSeconds -lt $Seconds) {
        $available = $serial.BytesToRead
        if ($available -le 0) {
            Start-Sleep -Milliseconds 2
            continue
        }
        $count = [Math]::Min($available, $buffer.Length)
        $read = $serial.Read($buffer, 0, $count)
        for ($i = 0; $i -lt $read; $i++) {
            $raw.Add($buffer[$i])
        }
    }
} finally {
    $stopwatch.Stop()
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
}

[System.IO.File]::WriteAllBytes($rawPath, $raw.ToArray())

$rows = [System.Collections.Generic.List[object]]::new()
$i = 0
$resyncs = 0
$missing = 0
$previousSequence = -1
$unwrapped = 0

while ($i + 8 -lt $raw.Count) {
    if ($raw[$i] -ne 0xA5 -or $raw[$i + 1] -ne 0x5A) {
        $resyncs++
        $i++
        continue
    }

    $sequence = ([int]$raw[$i + 2] -shl 8) -bor [int]$raw[$i + 3]
    $adc = (([int]$raw[$i + 4] -band 0x0F) -shl 8) -bor [int]$raw[$i + 5]
    $correctedUnsigned = ([int]$raw[$i + 6] -shl 8) -bor [int]$raw[$i + 7]
    $corrected = if ($correctedUnsigned -ge 0x8000) { $correctedUnsigned - 0x10000 } else { $correctedUnsigned }
    $flags = [int]$raw[$i + 8]

    if (([int]$raw[$i + 4] -band 0xF0) -ne 0 -or ($flags -band 0xFC) -ne 0) {
        $resyncs++
        $i++
        continue
    }

    if ($previousSequence -ge 0) {
        $delta = ($sequence - $previousSequence) -band 0xFFFF
        if ($delta -eq 0 -or $delta -gt 1000) {
            $resyncs++
            $i++
            continue
        }
        $missing += $delta - 1
        $unwrapped += $delta
    }

    $rows.Add([pscustomobject]@{
        time_s = [Math]::Round($unwrapped / [double]$sampleRateHz, 3)
        sample_index = $unwrapped
        seq16 = $sequence
        adc_lsb = $adc
        corrected_lsb = $corrected
        event_flag = $flags -band 1
        freeze_flag = ($flags -shr 1) -band 1
    })
    $previousSequence = $sequence
    $i += 9
}

$rows | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
Write-Host "CAPTURE_COMPLETE bytes=$($raw.Count) packets=$($rows.Count)"
Write-Host "RESYNCS=$resyncs MISSING_SAMPLES=$missing"
Write-Host "RAW_FILE=$rawPath"
Write-Host "CSV_FILE=$csvPath"
if ($missing -gt 0) {
    Write-Warning 'Missing samples detected. Confirm that LED15 stayed off.'
}
