[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InputFile,
    [string]$OutputFile = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($OutputFile)) {
    $OutputFile = [System.IO.Path]::ChangeExtension($InputFile, '.decoded.csv')
}

$raw = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $InputFile))
$rows = [System.Collections.Generic.List[object]]::new()
$i = 0
$resyncs = 0
$missing = 0
$previousSequence = -1
$unwrapped = 0

while ($i + 8 -lt $raw.Length) {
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
        time_s = [Math]::Round($unwrapped / 1000.0, 3)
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

$rows | Export-Csv -LiteralPath $OutputFile -NoTypeInformation -Encoding UTF8
Write-Host "DECODE_COMPLETE bytes=$($raw.Length) packets=$($rows.Count)"
Write-Host "RESYNCS=$resyncs MISSING_SAMPLES=$missing"
Write-Host "CSV_FILE=$OutputFile"
