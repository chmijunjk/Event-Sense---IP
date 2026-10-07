# AER open-access paper downloader
# Downloads public PDFs and validates the PDF header and file size.

param(
    [string]$OutputDir = (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "..\02_papers")
)

$ErrorActionPreference = "Continue"
$OutputDir = [System.IO.Path]::GetFullPath($OutputDir)
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$papers = @(
    @{ n = "01_Boahen2000_Point-to-Point_AER.pdf";              u = "https://web.stanford.edu/group/brainsinsilicon/documents/00_journ_IEEEtsc_Point.pdf" },
    @{ n = "02_Boahen2004_BurstMode_I_Transmitter.pdf";         u = "https://web.stanford.edu/group/brainsinsilicon/documents/04_journ_IEEEtcs_AERChanI.pdf" },
    @{ n = "03_Boahen2004_BurstMode_II_Receiver.pdf";           u = "https://web.stanford.edu/group/brainsinsilicon/documents/04_journ_IEEEtcs_AERChanII.pdf" },
    @{ n = "04_Boahen2004_BurstMode_III_Analysis.pdf";          u = "https://web.stanford.edu/group/brainsinsilicon/documents/04_journ_IEEEtcs_AERChanIII.pdf" },
    @{ n = "05_ImamManohar2011_TokenRing_AER.pdf";              u = "https://csl.yale.edu/~rajit/ps/aer.pdf" },
    @{ n = "06_CulurcielloAndreou2003_Access_Topologies.pdf";   u = "https://e-lab.github.io/data/papers/TNN2003.pdf" },
    @{ n = "08_Gallego2019_EventBasedVision_Survey.pdf";        u = "https://arxiv.org/pdf/1904.08405" },
    @{ n = "09_QiaoIndiveri2019_Bidirectional_AER.pdf";         u = "https://arxiv.org/pdf/1908.07413" },
    @{ n = "10_QiaoIndiveri2019_BitSerial_LVDS_AER.pdf";        u = "https://arxiv.org/pdf/1908.06532" },
    @{ n = "11_Mayr2025_UDP_Packet_AER.pdf";                    u = "https://arxiv.org/pdf/2501.09128" },
    @{ n = "12_Lichtsteiner2008_DVS_128x128.pdf";               u = "https://services.ini.uzh.ch/admin/extras/doc_get.php?id=42506" },
    @{ n = "13_PurohitManohar2021_Hierarchical_Token_Rings.pdf";u = "https://csl.yale.edu/~rajit/ps/htr.pdf" }
)

function Test-PdfFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -lt 1024) { return $false }
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $bytes = New-Object byte[] 4
        if ($stream.Read($bytes, 0, 4) -ne 4) { return $false }
        return ([System.Text.Encoding]::ASCII.GetString($bytes) -eq "%PDF")
    }
    finally {
        $stream.Dispose()
    }
}

Write-Host "Checking $($papers.Count) public AER papers." -ForegroundColor Cyan
$ok = 0

foreach ($paper in $papers) {
    $target = Join-Path $OutputDir $paper.n
    if (Test-PdfFile -Path $target) {
        Write-Host ("[OK]   " + $paper.n) -ForegroundColor DarkGray
        $ok++
        continue
    }

    try {
        Invoke-WebRequest -UseBasicParsing -Uri $paper.u -OutFile $target -UserAgent "Mozilla/5.0" -TimeoutSec 120
        if (-not (Test-PdfFile -Path $target)) {
            throw "The response is not a valid PDF."
        }
        $kb = [math]::Round((Get-Item -LiteralPath $target).Length / 1KB)
        Write-Host ("[DONE] " + $paper.n + " (" + $kb + " KB)") -ForegroundColor Green
        $ok++
    }
    catch {
        Write-Host ("[FAIL] " + $paper.n + " - " + $_.Exception.Message) -ForegroundColor Red
        Write-Host ("       " + $paper.u) -ForegroundColor DarkYellow
        if (Test-Path -LiteralPath $target) {
            Remove-Item -LiteralPath $target -Force
        }
    }
}

Write-Host ""
Write-Host "$ok / $($papers.Count) papers available." -ForegroundColor Cyan
Write-Host "No public author copy was confirmed for 07 Georgiou & Andreou (2006)." -ForegroundColor Yellow
Write-Host "DOI: https://doi.org/10.1049/el:20063914" -ForegroundColor Yellow
