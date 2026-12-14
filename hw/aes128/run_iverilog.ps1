param(
    [string]$Testbench = "all",
    [string]$OutputDir = "simulation/iverilog"
)

$ErrorActionPreference = "Stop"

function Require-Command {
    param([string]$Name)

    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Write-Error "Required command '$Name' was not found in PATH. Install Icarus Verilog and retry."
        exit 1
    }
}

Require-Command "iverilog"
Require-Command "vvp"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$srcDir = Join-Path $scriptDir "rtl"
$tbDir = Join-Path $scriptDir "tb"
$outDir = Join-Path $scriptDir $OutputDir

New-Item -Path $outDir -ItemType Directory -Force | Out-Null

$srcFiles = Get-ChildItem -Path $srcDir -Filter "*.sv" -File |
    Where-Object { $_.Name -notlike "*.bak" } |
    Select-Object -ExpandProperty FullName

if ($srcFiles.Count -eq 0) {
    Write-Error "No source .sv files found in '$srcDir'."
    exit 1
}

$tbFiles = Get-ChildItem -Path $tbDir -Filter "*_tb.sv" -File |
    Where-Object { $_.Name -notlike "*.bak" }

if ($tbFiles.Count -eq 0) {
    Write-Error "No testbench files matching '*_tb.sv' found in '$tbDir'."
    exit 1
}

if ($Testbench -ne "all") {
    $targetFileName = if ($Testbench.EndsWith(".sv")) { $Testbench } else { "$Testbench.sv" }
    $tbFiles = $tbFiles | Where-Object { $_.Name -eq $targetFileName }

    if ($tbFiles.Count -eq 0) {
        $available = (Get-ChildItem -Path $tbDir -Filter "*_tb.sv" -File |
            Where-Object { $_.Name -notlike "*.bak" } |
            Select-Object -ExpandProperty BaseName) -join ", "
        Write-Error "Testbench '$Testbench' not found. Available: $available"
        exit 1
    }
}

$failed = @()

foreach ($tb in $tbFiles) {
    $tbName = $tb.BaseName
    $outFile = Join-Path $outDir "$tbName.out"
    $logFile = Join-Path $outDir "$tbName.log"

    Write-Host "==> Compiling $tbName"
    & iverilog -g2012 -Wall -o $outFile @srcFiles $tb.FullName

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Compilation failed for $tbName" -ForegroundColor Red
        $failed += $tbName
        continue
    }

    Write-Host "==> Running $tbName"
    Push-Location $outDir
    try {
        & vvp $outFile 2>&1 | Tee-Object -FilePath $logFile
    }
    finally {
        Pop-Location
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Simulation failed for $tbName" -ForegroundColor Red
        $failed += $tbName
        continue
    }

    Write-Host "Completed $tbName (log: $logFile)" -ForegroundColor Green
}

if ($failed.Count -gt 0) {
    Write-Host "Failed testbenches: $($failed -join ', ')" -ForegroundColor Red
    exit 1
}

Write-Host "All selected testbenches finished successfully." -ForegroundColor Green
