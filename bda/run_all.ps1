#Requires -Version 5.1
<#
.SYNOPSIS
    Start the Big Data project and optionally run all notebooks from the beginning.

.DESCRIPTION
    This script is resumable. It starts Docker Desktop if needed, starts the
    "bigdata" container, waits for JupyterLab/HDFS, checks the local datasets,
    generates the Phase 3 samples if missing, uploads only missing files to
    HDFS, and (unless -SkipNotebooks is used) executes Phase 2, the Phase 3
    MapReduce jobs, the Phase 3 notebook and Phase 4 in order.

    No dataset is deleted. HDFS files that already exist are left alone unless
    -ForceUpload is passed. It never runs "docker compose down -v".

.PARAMETER Build
    Force "docker compose up -d --build" (rebuild the image).

.PARAMETER SkipNotebooks
    Only start Docker/Jupyter, verify datasets and prepare HDFS. Do not execute
    the notebooks.

.PARAMETER ForceUpload
    Re-upload the datasets to HDFS even if the HDFS paths already exist.

.PARAMETER ForceSamples
    Regenerate flights_10.csv and flights_50.csv even if they already exist.

.PARAMETER NoBrowser
    Do not open http://localhost:8888 at the end.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1 -SkipNotebooks

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1 -Build -ForceUpload
#>
[CmdletBinding()]
param(
    [switch]$Build,
    [switch]$SkipNotebooks,
    [switch]$ForceUpload,
    [switch]$ForceSamples,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$BdaDir       = $PSScriptRoot
$ProjectRoot  = Split-Path -Parent $BdaDir
$WorkDir      = Join-Path $BdaDir 'work'
$DataDir      = Join-Path $WorkDir 'data'
$Phase3Dir    = Join-Path $WorkDir 'phase3'
$ExecutedDir  = Join-Path $WorkDir 'executed'
$Container    = 'bigdata'
$SetupDoc     = 'docs/DATASET_SETUP.md'

function Write-Step {
    param([string]$Message)
    Write-Host "`n=== $Message ===" -ForegroundColor Cyan
}

function Write-Info {
    param([string]$Message)
    Write-Host "  $Message"
}

function Fail {
    param([string]$Message)
    Write-Host "`nERROR: $Message" -ForegroundColor Red
    exit 1
}

function Test-DockerReady {
    docker info *> $null
    return ($LASTEXITCODE -eq 0)
}

function Test-HdfsPath {
    param([string]$Path)
    docker exec $Container hdfs dfs -test -e $Path *> $null
    return ($LASTEXITCODE -eq 0)
}

# ---------------------------------------------------------------------------
# 1. Docker
# ---------------------------------------------------------------------------
Write-Step 'Checking Docker'

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Fail 'Docker CLI was not found. Install Docker Desktop and reopen the terminal.'
}

if (-not (Test-DockerReady)) {
    $dockerDesktopCandidates = @()
    if ($env:ProgramFiles) {
        $dockerDesktopCandidates += (Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe')
    }
    if ($env:LOCALAPPDATA) {
        $dockerDesktopCandidates += (Join-Path $env:LOCALAPPDATA 'Docker\Docker\Docker Desktop.exe')
    }
    $dockerDesktop = $dockerDesktopCandidates |
        Where-Object { Test-Path $_ } |
        Select-Object -First 1

    if ($dockerDesktop) {
        Write-Info "Starting Docker Desktop: $dockerDesktop"
        Start-Process -FilePath $dockerDesktop | Out-Null

        $deadline = (Get-Date).AddMinutes(3)
        while ((Get-Date) -lt $deadline -and -not (Test-DockerReady)) {
            Start-Sleep -Seconds 3
        }
    }
}

if (-not (Test-DockerReady)) {
    Fail 'Docker Desktop is not running. Start it manually, wait until it is ready, then rerun this script.'
}

# ---------------------------------------------------------------------------
# 2. Container
# ---------------------------------------------------------------------------
Write-Step 'Starting the bigdata container'

Push-Location $BdaDir
try {
    if ($Build) {
        docker compose up -d --build
    } else {
        docker compose up -d
    }
    if ($LASTEXITCODE -ne 0) {
        Fail 'docker compose up failed.'
    }
} finally {
    Pop-Location
}

# ---------------------------------------------------------------------------
# 3. Wait for JupyterLab and HDFS
# ---------------------------------------------------------------------------
Write-Step 'Waiting for JupyterLab and HDFS'

$jupyterReady = $false
$hdfsReady    = $false
$deadline     = (Get-Date).AddMinutes(5)

while ((Get-Date) -lt $deadline -and -not ($jupyterReady -and $hdfsReady)) {
    if (-not $jupyterReady) {
        try {
            $response = Invoke-WebRequest 'http://localhost:8888' -UseBasicParsing -TimeoutSec 15
            $jupyterReady = ($response.StatusCode -eq 200)
        } catch { }
    }
    if (-not $hdfsReady) {
        try {
            $response = Invoke-WebRequest 'http://localhost:9870' -UseBasicParsing -TimeoutSec 15
            $hdfsReady = ($response.StatusCode -eq 200)
        } catch { }
    }
    if (-not ($jupyterReady -and $hdfsReady)) {
        Start-Sleep -Seconds 2
    }
}

if (-not $jupyterReady) {
    docker logs $Container --tail 50
    Fail 'JupyterLab did not become ready on http://localhost:8888. See the container logs above.'
}
if (-not $hdfsReady) {
    docker logs $Container --tail 50
    Fail 'HDFS did not become ready on http://localhost:9870. See the container logs above.'
}

Write-Info 'JupyterLab: http://localhost:8888'
Write-Info 'HDFS UI:    http://localhost:9870'

# ---------------------------------------------------------------------------
# 4. Local datasets
# ---------------------------------------------------------------------------
Write-Step 'Checking local datasets'

$flights  = Join-Path $DataDir 'flights.csv'
$airlines = Join-Path $DataDir 'airlines.csv'
$airports = Join-Path $DataDir 'airports.csv'
$sample10 = Join-Path $Phase3Dir 'flights_10.csv'
$sample50 = Join-Path $Phase3Dir 'flights_50.csv'

foreach ($small in @($airlines, $airports)) {
    if (-not (Test-Path $small)) {
        $name = Split-Path -Leaf $small
        Fail @"
Required small dataset $name is missing.
Expected path: $small
It is tracked by Git, so restore it with:
  git -C "$ProjectRoot" restore -- bda/work/data/$name
See $SetupDoc for details.
"@
    }
}

if (-not (Test-Path $flights)) {
    Fail @"
Required dataset flights.csv was not found.
Expected path: $flights
Download it from Kaggle and place it there. Do not rename it.
See $SetupDoc for instructions.
"@
}

if ((Get-Item $flights).Length -lt (500 * 1MB)) {
    Fail @"
The local flights.csv looks incomplete (smaller than 500 MB).
Expected path: $flights
See $SetupDoc for the expected size and download instructions.
"@
}

# ---------------------------------------------------------------------------
# 5. Phase 3 samples
# ---------------------------------------------------------------------------
Write-Step 'Preparing Phase 3 samples'

if ($ForceSamples -or -not (Test-Path $sample10)) {
    Write-Info 'Generating flights_10.csv (10% sample, seed 42)...'
    docker exec $Container bash -lc "awk 'BEGIN{srand(42)} NR==1 || rand()<0.10' /work/data/flights.csv > /work/phase3/flights_10.csv"
    if ($LASTEXITCODE -ne 0) {
        Fail 'Could not generate flights_10.csv inside the container.'
    }
} else {
    Write-Info 'Already exists: bda\work\phase3\flights_10.csv'
}

if ($ForceSamples -or -not (Test-Path $sample50)) {
    Write-Info 'Generating flights_50.csv (50% sample, seed 42)...'
    docker exec $Container bash -lc "awk 'BEGIN{srand(42)} NR==1 || rand()<0.50' /work/data/flights.csv > /work/phase3/flights_50.csv"
    if ($LASTEXITCODE -ne 0) {
        Fail 'Could not generate flights_50.csv inside the container.'
    }
} else {
    Write-Info 'Already exists: bda\work\phase3\flights_50.csv'
}

foreach ($sample in @($sample10, $sample50)) {
    if (-not (Test-Path $sample) -or (Get-Item $sample).Length -lt 1KB) {
        Fail "Phase 3 sample is missing or empty: $sample"
    }
}

# ---------------------------------------------------------------------------
# 6. HDFS
# ---------------------------------------------------------------------------
Write-Step 'Checking HDFS data'

docker exec $Container hdfs dfs -mkdir -p `
    /bda/raw/flights /bda/raw/airlines /bda/raw/airports `
    /bda/samples/s10 /bda/samples/s50 /bda/out *> $null

if ($LASTEXITCODE -ne 0) {
    Fail 'Could not create the HDFS directories.'
}

$uploads = @(
    @{ Source = '/work/data/flights.csv';          Hdfs = '/bda/raw/flights/flights.csv';    Dir = '/bda/raw/flights/' },
    @{ Source = '/work/data/airlines.csv';         Hdfs = '/bda/raw/airlines/airlines.csv';  Dir = '/bda/raw/airlines/' },
    @{ Source = '/work/data/airports.csv';         Hdfs = '/bda/raw/airports/airports.csv';  Dir = '/bda/raw/airports/' },
    @{ Source = '/work/phase3/flights_10.csv';     Hdfs = '/bda/samples/s10/flights_10.csv'; Dir = '/bda/samples/s10/' },
    @{ Source = '/work/phase3/flights_50.csv';     Hdfs = '/bda/samples/s50/flights_50.csv'; Dir = '/bda/samples/s50/' }
)

foreach ($item in $uploads) {
    if ($ForceUpload -or -not (Test-HdfsPath $item.Hdfs)) {
        Write-Info "Uploading $($item.Hdfs)..."
        docker exec $Container hdfs dfs -put -f $item.Source $item.Dir
        if ($LASTEXITCODE -ne 0) {
            Fail "Could not upload $($item.Source) to $($item.Hdfs)."
        }
    } else {
        Write-Info "Already in HDFS: $($item.Hdfs)"
    }
}

# ---------------------------------------------------------------------------
# 7. Notebooks
# ---------------------------------------------------------------------------
docker exec $Container mkdir -p /work/figures /work/executed *> $null
if ($LASTEXITCODE -ne 0) {
    Fail 'Could not create the work/figures and work/executed directories in the container.'
}

if (-not $SkipNotebooks) {
    Write-Step 'Running Phase 2 notebook (cleaning and EDA)'
    docker exec $Container bash -lc "cd /work && jupyter nbconvert --to notebook --execute --ExecutePreprocessor.timeout=-1 --output-dir=/work/executed --output=phase2_cleaning_eda.executed.ipynb /work/phase2_cleaning_eda.ipynb"
    if ($LASTEXITCODE -ne 0) {
        Fail 'Phase 2 notebook failed. Fix the error shown above and rerun this script.'
    }

    Write-Step 'Running the Phase 3 MapReduce jobs'
    docker exec $Container bash -lc "cd /work/phase3 && chmod +x run_mr.sh && ./run_mr.sh 10 /bda/samples/s10/flights_10.csv && ./run_mr.sh 50 /bda/samples/s50/flights_50.csv && ./run_mr.sh 100 /bda/raw/flights/flights.csv"
    if ($LASTEXITCODE -ne 0) {
        Fail 'One of the Phase 3 MapReduce jobs failed. See the output above.'
    }

    Write-Step 'Running Phase 3 notebook (MapReduce / Spark / Pandas comparison)'
    docker exec $Container bash -lc "cd /work && jupyter nbconvert --to notebook --execute --ExecutePreprocessor.timeout=-1 --output-dir=/work/executed --output=phase3_performance.executed.ipynb /work/phase3_performance.ipynb"
    if ($LASTEXITCODE -ne 0) {
        Fail 'Phase 3 notebook failed. Fix the error shown above and rerun this script.'
    }

    Write-Step 'Running Phase 4 notebook (MLlib)'
    docker exec $Container bash -lc "cd /work && jupyter nbconvert --to notebook --execute --ExecutePreprocessor.timeout=-1 --output-dir=/work/executed --output=phase4_mllib.executed.ipynb /work/phase4_mllib.ipynb"
    if ($LASTEXITCODE -ne 0) {
        Fail 'Phase 4 notebook failed. Fix the error shown above and rerun this script.'
    }
} else {
    Write-Step 'Skipping notebook execution (-SkipNotebooks)'
    Write-Info 'The environment is ready. Open http://localhost:8888 and run the notebooks manually.'
}

# ---------------------------------------------------------------------------
# 8. Done
# ---------------------------------------------------------------------------
Write-Step 'Done'
Write-Info 'JupyterLab: http://localhost:8888'
Write-Info 'HDFS UI:    http://localhost:9870'
if (-not $SkipNotebooks) {
    Write-Info 'Executed notebook copies: bda\work\executed\'
}
Write-Info 'To stop the container: cd bda; docker compose stop'
Write-Info 'Never run: docker compose down -v'

if (-not $NoBrowser) {
    Start-Process 'http://localhost:8888' | Out-Null
}
