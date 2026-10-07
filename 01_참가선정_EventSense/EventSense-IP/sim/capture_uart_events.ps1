[CmdletBinding()]
param(
    [string]$Port = 'COM4',
    [ValidateRange(1, 3600)]
    [int]$Seconds = 30,
    [string]$OutputDirectory = ''
)

$ErrorActionPreference = 'Stop'
$scriptDirectory = Split-Path -Parent $MyInvocation.MyCommand.Path
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $OutputDirectory = Join-Path $scriptDirectory 'captures'
}
$sampleRateHz = 1000
$baudRate = 115200
$header = 0xA5

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$rawPath = Join-Path $OutputDirectory "eventsense_$stamp.bin"
$csvPath = Join-Path $OutputDirectory "eventsense_$stamp.csv"

$raw = [System.Collections.Generic.List[byte]]::new()
$events = [System.Collections.Generic.List[object]]::new()
$serial = [System.IO.Ports.SerialPort]::new($Port, $baudRate, 'None', 8, 'One')
$serial.ReadTimeout = 50
$serial.WriteTimeout = 50
$buffer = [byte[]]::new(4096)
$parseState = 0
$highByte = 0
$resyncs = 0
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

try {
    $serial.Open()
    Write-Host "CAPTURE_READY port=$Port seconds=$Seconds baud=$baudRate"
    Write-Host 'Press and release the FSR several times now.'

    while ($stopwatch.Elapsed.TotalSeconds -lt $Seconds) {
        $available = $serial.BytesToRead
        if ($available -le 0) {
            Start-Sleep -Milliseconds 5
            continue
        }

        $count = [Math]::Min($available, $buffer.Length)
        $read = $serial.Read($buffer, 0, $count)
        for ($i = 0; $i -lt $read; $i++) {
            $byte = $buffer[$i]
            $raw.Add($byte)

            switch ($parseState) {
                0 {
                    if ($byte -eq $header) {
                        $parseState = 1
                    } else {
                        $resyncs++
                    }
                }
                1 {
                    $highByte = [int]$byte
                    $parseState = 2
                }
                2 {
                    $unsigned = ($highByte -shl 8) -bor [int]$byte
                    $signed = if ($unsigned -ge 0x8000) { $unsigned - 0x10000 } else { $unsigned }
                    $events.Add([pscustomobject]@{
                        time_s = [Math]::Round($stopwatch.Elapsed.TotalSeconds, 4)
                        event_index = $events.Count + 1
                        value_lsb = $signed
                        value_hex = ('0x{0:X4}' -f $unsigned)
                    })
                    $parseState = 0
                }
            }
        }
    }
} finally {
    $stopwatch.Stop()
    if ($serial.IsOpen) {
        $serial.Close()
    }
    $serial.Dispose()
}

[System.IO.File]::WriteAllBytes($rawPath, $raw.ToArray())
if ($events.Count -gt 0) {
    $events | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
} else {
    'time_s,event_index,value_lsb,value_hex' | Set-Content -LiteralPath $csvPath -Encoding UTF8
}

$totalSamples = $Seconds * $sampleRateHz
$compression = 100.0 * (1.0 - ($events.Count / [double]$totalSamples))

Write-Host "CAPTURE_COMPLETE bytes=$($raw.Count) events=$($events.Count) resyncs=$resyncs"
if ($events.Count -gt 0) {
    $values = @($events | ForEach-Object value_lsb)
    Write-Host "VALUE_RANGE min=$([Linq.Enumerable]::Min([int[]]$values)) max=$([Linq.Enumerable]::Max([int[]]$values))"
}
Write-Host ('MEASURED_COMPRESSION={0:F3}%' -f $compression)
Write-Host "RAW_FILE=$rawPath"
Write-Host "CSV_FILE=$csvPath"
