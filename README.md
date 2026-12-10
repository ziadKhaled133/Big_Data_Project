# Big Data Analytics Final Project: 2015 Flight Delays and Cancellations

An end-to-end Big Data pipeline for the Kaggle dataset
[**2015 Flight Delays and Cancellations**](https://www.kaggle.com/datasets/usdot/flight-delays)
(published by `usdot`, 5,819,079 US domestic flights).

The project stores the raw data in HDFS, cleans and explores it with PySpark and
Spark SQL, compares Hadoop MapReduce (Hadoop Streaming), PySpark RDD, PySpark
DataFrame and Pandas on the same task (average arrival delay per airline), and
trains two Spark MLlib models to predict whether a flight arrives more than 15
minutes late. Everything runs in one Docker container with Hadoop 3.3.6,
PySpark 3.5.1 and JupyterLab.

Detailed background and the original submission notes are in
[`bda/README.md`](bda/README.md) and [`bda/RUN_GUIDE.md`](bda/RUN_GUIDE.md).
Those documents describe the original `submission/` layout; in this repository
the notebooks and scripts are already in `bda/work/`, so no copy step is
needed.

## Repository layout

```text
Big_Data_Project/
├── .gitignore
├── README.md                     <- this file
├── docs/
│   ├── DATASET_SETUP.md          <- dataset download and placement guide
│   ├── BDA_Final_Report.pdf
│   └── screenshots/
└── bda/
    ├── Dockerfile
    ├── docker-compose.yml
    ├── start.sh
    ├── README.md
    ├── RUN_GUIDE.md
    ├── conf/
    │   ├── core-site.xml
    │   └── hdfs-site.xml
    └── work/                     <- mounted into the container as /work
        ├── requirements.txt
        ├── dataset_checks.py
        ├── phase2_cleaning_eda.ipynb
        ├── phase3_performance.ipynb
        ├── phase4_mllib.ipynb
        ├── data/
        ├── phase3/
        └── figures/
```

## Prerequisites

- Windows 10/11 with **Docker Desktop** and the **WSL 2 backend** enabled.
- About **8 GB of RAM** available to WSL 2 (the project was run with the
  default 7.7 GB).
- About **5 GB of free disk space** for the image and HDFS data, plus about
  1 GB for the CSV datasets.
- Internet access for the first Docker build (Hadoop and the Python packages are
  downloaded during the build).
- A **Kaggle account** for the dataset download.
- PowerShell (or another terminal) and Git.
- Python packages are installed **inside the container** from
  `bda/work/requirements.txt`: `pyspark==3.5.1`, `pandas`, `numpy`,
  `matplotlib`, `seaborn`, `jupyterlab`. Java 11 and Hadoop 3.3.6 are installed
  by the `Dockerfile`. Nothing has to be installed on the Windows host except
  Docker Desktop and Git.

## Installation

```bash
git clone https://github.com/ziadKhaled133/Big_Data_Project.git
cd Big_Data_Project/bda
docker compose up -d --build
```

The first build takes about 13 minutes (the Hadoop download is the slow part).
Later builds use the Docker cache.

The container publishes these local-only pages:

- JupyterLab: <http://localhost:8888> (no token or password)
- HDFS web page: <http://localhost:9870>
- Spark web page: <http://localhost:4040> (only while a Spark session is running)

## Dataset setup

Git tracks only the small lookup files (`airlines.csv` and `airports.csv`).
The large datasets are intentionally **not** committed:

- `bda/work/data/flights.csv` (about 565 MiB)
- `bda/work/phase3/flights_10.csv` (about 56.5 MiB)
- `bda/work/phase3/flights_50.csv` (about 282.5 MiB)

Download `flights.csv` from Kaggle and place it at
`bda/work/data/flights.csv`. The Phase 3 sample files are generated locally
from `flights.csv`; they are not downloaded.

**Full instructions, expected sizes, verification steps and HDFS upload
commands:** [`docs/DATASET_SETUP.md`](docs/DATASET_SETUP.md).

Quick version (run from the repository root):

```powershell
# After downloading and extracting the Kaggle archive:
Copy-Item .\path\to\flights.csv  .\bda\work\data\flights.csv
```

Then generate the Phase 3 samples inside the container:

```bash
docker exec -it bigdata bash
cd /work/phase3
awk 'BEGIN{srand(42)} NR==1 || rand()<0.10' /work/data/flights.csv > /work/phase3/flights_10.csv
awk 'BEGIN{srand(42)} NR==1 || rand()<0.50' /work/data/flights.csv > /work/phase3/flights_50.csv
```

## One-command runner (Windows)

After `bda/work/data/flights.csv` is in place, you can start the environment and
run the complete pipeline with one command.

Double-click:

```text
bda\RUN_PROJECT.bat
```

Or run it from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1
```

The script is designed to be **resumable** after shutting down the PC:

1. Starts Docker Desktop if needed.
2. Starts the `bigdata` container.
3. Waits for JupyterLab and HDFS.
4. Checks the local datasets.
5. Generates the Phase 3 samples only if they are missing.
6. Uploads only the files that are missing from HDFS.
7. Runs Phase 2, the Phase 3 MapReduce jobs, Phase 3 and Phase 4 in order.
8. Opens <http://localhost:8888> when finished.

It does **not** delete datasets and never runs `docker compose down -v`.

Useful options:

| Option | Effect |
|---|---|
| `-SkipNotebooks` | Start Docker/Jupyter and prepare datasets/HDFS only. |
| `-Build` | Force a Docker image rebuild. |
| `-ForceUpload` | Re-upload all datasets to HDFS. |
| `-ForceSamples` | Regenerate `flights_10.csv` and `flights_50.csv`. |
| `-NoBrowser` | Do not open JupyterLab automatically. |

Examples:

```powershell
# Only start Jupyter and prepare the data
powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1 -SkipNotebooks

# Rebuild the image and re-upload the data
powershell -ExecutionPolicy Bypass -File .\bda\run_all.ps1 -Build -ForceUpload
```

A full run executes all three notebooks and can take a long time. Executed
copies are written to `bda/work/executed/` so the original notebooks are not
overwritten.

## Running the project

Run the phases in order. Shut down each notebook's kernel before opening the
next one (in JupyterLab: **Kernel → Shut Down Kernel**), because every notebook
starts its own Spark session with 4 GB of driver memory and the container has
limited memory.

### 1. Upload the datasets to HDFS

Open a terminal in the container:

```bash
docker exec -it bigdata bash

hdfs dfs -mkdir -p /bda/raw/flights /bda/raw/airlines /bda/raw/airports
hdfs dfs -put /work/data/flights.csv   /bda/raw/flights/
hdfs dfs -put /work/data/airlines.csv  /bda/raw/airlines/
hdfs dfs -put /work/data/airports.csv  /bda/raw/airports/

hdfs dfs -mkdir -p /bda/samples/s10 /bda/samples/s50 /bda/out
hdfs dfs -put /work/phase3/flights_10.csv /bda/samples/s10/
hdfs dfs -put /work/phase3/flights_50.csv /bda/samples/s50/

hdfs dfs -ls -R -h /bda
```

### 2. Phase 2 — cleaning and exploratory analysis

In JupyterLab (<http://localhost:8888>) open
`phase2_cleaning_eda.ipynb` and run it top to bottom.

- Reads `/bda/raw` from HDFS.
- Writes cleaned Parquet tables to `/bda/clean/flights_completed` and
  `/bda/clean/flights_cancelled`.
- Saves charts to `bda/work/figures/` (visible as `/work/figures/` in the
  container).

### 3. Phase 3 — MapReduce, PySpark and Pandas comparison

In the container terminal:

```bash
cd /work/phase3
chmod +x run_mr.sh

./run_mr.sh 10  /bda/samples/s10/flights_10.csv
./run_mr.sh 50  /bda/samples/s50/flights_50.csv
./run_mr.sh 100 /bda/raw/flights/flights.csv
```

Each call runs the Hadoop Streaming job three times and writes one log per run
to `bda/work/phase3/`. Run the `100` case before opening the notebook: the
notebook's correctness check reads `/bda/out/mr_100`.

Then open `phase3_performance.ipynb` and run it top to bottom. Run it alone,
with no other notebook kernel active, so the timings are fair. It writes
`timings_all_runs.csv`, `timings_summary.csv` and the timing chart to
`bda/work/`.

The Hadoop times in the notebook's first code cell were measured earlier with
`run_mr.sh`; they are not read from your new logs. Edit that cell if you want
your own Hadoop times in the comparison table.

### 4. Phase 4 — MLlib machine learning

Open `phase4_mllib.ipynb` and run it top to bottom. It reads
`/bda/clean/flights_completed`, so Phase 2 must have completed first. It uses a
30% sample and an 80/20 train/test split, trains Logistic Regression and Random
Forest, and saves the result charts to `bda/work/figures/`.

### Stopping and restarting

From the `bda/` folder:

```bash
docker compose stop      # stop; HDFS data is kept
docker compose start     # start again
docker compose logs --tail 30
```

**Never run `docker compose down -v`.** It deletes the Docker volume that holds
the HDFS data, so you would have to upload the datasets and rerun all phases.

## Expected results

Timings depend on the machine. The data counts and model metrics should match
the original run:

- `flights.csv`: 5,819,079 rows.
- Cleaning: 5,714,008 completed and 89,884 cancelled flights.
- MapReduce, PySpark RDD, PySpark DataFrame and Pandas produce identical
  average-delay results.
- MLlib test AUC: about 0.639 for Logistic Regression and 0.647 for Random
  Forest.

The full expected timing table is in [`bda/README.md`](bda/README.md).

## Documentation

- [`docs/DATASET_SETUP.md`](docs/DATASET_SETUP.md) — dataset download,
  generation, placement and HDFS upload instructions.
- [`bda/README.md`](bda/README.md) — detailed project description, design and
  expected results.
- [`bda/RUN_GUIDE.md`](bda/RUN_GUIDE.md) — step-by-step run guide with checks.
- `docs/BDA_Final_Report.pdf` — the complete project report.

## Notes and limitations

- Single HDFS node with replication factor 1 (no fault tolerance).
- Hadoop MapReduce and Spark run in local mode (no YARN, no cluster), so the
  performance comparison does not describe a real cluster.
- October flights use numeric airport IDs instead of 3-letter codes and cannot
  be joined with `airports.csv`; airport and route analysis therefore covers
  11 months.
- Jupyter runs without a token or password and is bound to localhost only. Do
  not expose it to a network.
