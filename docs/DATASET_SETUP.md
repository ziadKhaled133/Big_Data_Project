# Dataset Setup

This page explains how to obtain every dataset used by the project, where each
file must be placed, and how to check that the setup is correct.

The project uses the Kaggle dataset **"2015 Flight Delays and Cancellations"**
published by `usdot` (U.S. Department of Transportation). The flight records
were collected and published by the DOT's Bureau of Transportation Statistics
(BTS).

- Dataset page: <https://www.kaggle.com/datasets/usdot/flight-delays>
- Direct download link used by the original project documentation:
  <https://www.kaggle.com/datasets/usdot/flight-delays?resource=download>
- Kaggle metadata lists the licence as **CC0: Public Domain**. The dataset page
  is the authoritative source for the current licence and attribution.

A Kaggle account and login are required to download the archive.

## 1. What is stored where

There are two storage locations:

1. **The repository working tree** (`bda/work/` on your computer). This is the
   folder mounted into the Docker container as `/work`.
2. **HDFS inside the Docker container** (`/bda/...`). The notebooks read the
   raw and cleaned data from HDFS, not directly from the working tree.

Git only tracks the small source datasets and the project files. The large CSV
files are intentionally excluded from GitHub.

## 2. Dataset summary

| Dataset | Purpose | Included in GitHub? | Source | Expected location on your computer | Approximate size |
|---|---|---|---|---|---|
| `airlines.csv` | Airline lookup table (`IATA_CODE` → airline name). Used in the Phase 2 joins and analysis. | **Yes** — tracked, small. | Kaggle archive above. | `bda/work/data/airlines.csv` | 359 bytes |
| `airports.csv` | Airport lookup table (`IATA_CODE` → airport, city, state). Used in the Phase 2 joins and route analysis. | **Yes** — tracked, small. | Kaggle archive above. | `bda/work/data/airports.csv` | 23,867 bytes (about 23 KiB) |
| `flights.csv` | Raw 2015 flight records (5,819,079 data rows plus the header). Input for every phase. | **No** — excluded, download separately. | Kaggle archive above. | `bda/work/data/flights.csv` | 592,406,591 bytes (about 565 MiB) |
| `flights_10.csv` | 10% random sample of `flights.csv` (seed 42, header kept). Used by the Phase 3 Pandas and Spark timings. | **No** — excluded, generated locally. | Generated from `flights.csv` with `awk` (command below). | `bda/work/phase3/flights_10.csv` | about 59,249,327 bytes (about 56.5 MiB) in this copy; line endings can change the exact size |
| `flights_50.csv` | 50% random sample of `flights.csv` (seed 42, header kept). Used by the Phase 3 Pandas and Spark timings. | **No** — excluded, generated locally. | Generated from `flights.csv` with `awk` (command below). | `bda/work/phase3/flights_50.csv` | about 296,244,350 bytes (about 282.5 MiB) in this copy; line endings can change the exact size |

The three large files are listed in the root `.gitignore`:

```text
bda/work/data/flights.csv
bda/work/phase3/flights_10.csv
bda/work/phase3/flights_50.csv
```

Do not rename, compress, or modify the original CSVs.

## 3. Download the large raw dataset

1. Open <https://www.kaggle.com/datasets/usdot/flight-delays?resource=download>
   and sign in to Kaggle.
2. Download the archive and extract it.
3. Copy these three files into the repository folder `bda/work/data/`:
   - `flights.csv`
   - `airlines.csv`
   - `airports.csv`

   `airlines.csv` and `airports.csv` are already tracked by Git, but copying all
   three files from the archive is the simplest way to ensure they match.

4. Keep the filenames exactly as shown. The notebooks and shell commands use
   these exact names.

### Verify the raw files (PowerShell, from the repository root)

```powershell
Get-Item .\bda\work\data\flights.csv,
         .\bda\work\data\airlines.csv,
         .\bda\work\data\airports.csv |
  Select-Object Name, Length
```

Expected sizes for this project's copy:

| File | Expected `Length` |
|---|---|
| `flights.csv` | `592406591` |
| `airlines.csv` | `359` |
| `airports.csv` | `23867` |

If Kaggle replaces the archive in the future, the byte size can differ. In that
case check that the header row is present and that the notebook reports
5,819,079 flight rows.

If the Kaggle link above is unavailable, search Kaggle manually for
**"2015 Flight Delays and Cancellations"** by `usdot`. No alternative mirror is
specified by this repository, so do not substitute an unverified copy.

## 4. Generate the Phase 3 samples

`flights_10.csv` and `flights_50.csv` are **not downloaded**; they are derived
from `flights.csv` with the same `awk` commands used in the original project.
Run them inside the container after the raw file is in `bda/work/data/`:

```bash
docker exec -it bigdata bash
cd /work/phase3

awk 'BEGIN{srand(42)} NR==1 || rand()<0.10' /work/data/flights.csv > /work/phase3/flights_10.csv
awk 'BEGIN{srand(42)} NR==1 || rand()<0.50' /work/data/flights.csv > /work/phase3/flights_50.csv
```

The `NR==1` part keeps the CSV header. The files are written to the mounted
folder, so they also appear on your computer at:

- `bda/work/phase3/flights_10.csv`
- `bda/work/phase3/flights_50.csv`

Verify them:

```bash
ls -lh /work/phase3/flights_10.csv /work/phase3/flights_50.csv
wc -l /work/phase3/flights_10.csv /work/phase3/flights_50.csv
```

In this project's copy, `flights.csv` has 5,819,080 lines including the header
(5,819,079 data rows), the 10% sample has 581,970 lines, and the 50% sample has
2,909,943 lines. Both samples include the header. With the same `awk` and seed
the counts should match; a different `awk` implementation can change the exact
draw.

## 5. Upload the data to HDFS

The notebooks read HDFS paths. After `docker compose up -d --build` has started
the container, run:

```bash
docker exec -it bigdata bash

hdfs dfs -mkdir -p /bda/raw/flights /bda/raw/airlines /bda/raw/airports
hdfs dfs -put /work/data/flights.csv   /bda/raw/flights/
hdfs dfs -put /work/data/airlines.csv  /bda/raw/airlines/
hdfs dfs -put /work/data/airports.csv  /bda/raw/airports/

hdfs dfs -mkdir -p /bda/samples/s10 /bda/samples/s50 /bda/out
hdfs dfs -put /work/phase3/flights_10.csv /bda/samples/s10/
hdfs dfs -put /work/phase3/flights_50.csv /bda/samples/s50/
```

If you need to upload again after changing a file, remove the old HDFS copy
first or use `hdfs dfs -put -f`.

Verify the upload:

```bash
hdfs dfs -ls -R -h /bda
hdfs fsck /bda/raw/flights/flights.csv -files -blocks
```

Expected for `flights.csv`: 592,406,591 bytes (shown as about 565.0 M), five
blocks, replication 1, and status `HEALTHY`.

### HDFS locations used by the code

| HDFS path | Created by | Used by |
|---|---|---|
| `/bda/raw/flights/flights.csv` | Manual upload | Phase 2, Phase 3 (100% case) |
| `/bda/raw/airlines/airlines.csv` | Manual upload | Phase 2 |
| `/bda/raw/airports/airports.csv` | Manual upload | Phase 2 |
| `/bda/samples/s10/flights_10.csv` | Manual upload | Phase 3 |
| `/bda/samples/s50/flights_50.csv` | Manual upload | Phase 3 |
| `/bda/clean/flights_completed` | Phase 2 notebook | Phase 4 |
| `/bda/clean/flights_cancelled` | Phase 2 notebook | Phase 2 analysis |
| `/bda/out/mr_100` | `run_mr.sh 100 ...` | Phase 3 correctness check |

`/bda/clean/*` and `/bda/out/*` are generated outputs, not downloadable
datasets. Keep them in HDFS; do not add them to Git.

## 6. Expected directory structure

```text
Big_Data_Project/
├── .gitignore
├── README.md
├── docs/
│   ├── DATASET_SETUP.md          <- this file
│   ├── BDA_Final_Report.pdf
│   ├── BDA_Part0_Environment_Setup.pdf
│   ├── BDA_Part1_Dataset_and_HDFS_Storage.pdf
│   ├── BDA_Part2_Cleaning_and_EDA.pdf
│   ├── BDA_Part3_Performance_Evaluation.pdf
│   ├── BDA_Part4_MLlib.pdf
│   ├── BDA_Part5_Insights_and_Conclusion.pdf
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
        ├── dataset_checks.py     <- preflight checks used by the notebooks
        ├── phase2_cleaning_eda.ipynb
        ├── phase3_performance.ipynb
        ├── phase4_mllib.ipynb
        ├── data/
        │   ├── airlines.csv      <- tracked (small)
        │   ├── airports.csv      <- tracked (small)
        │   └── flights.csv       <- NOT tracked; download it here
        ├── phase3/
        │   ├── mapper.py
        │   ├── combiner.py
        │   ├── reducer.py
        │   ├── run_mr.sh
        │   ├── flights_10.csv    <- NOT tracked; generate it here
        │   └── flights_50.csv    <- NOT tracked; generate it here
        └── figures/
            └── *.png
```

## 7. Missing-dataset errors

The notebooks import `bda/work/dataset_checks.py` and check their inputs before
starting Spark. If a file is missing, the first cell stops with a message such
as:

```text
Required dataset flights.csv was not found.
Expected local path: /work/data/flights.csv
Please download or generate it and place it at that path.
See docs/DATASET_SETUP.md for instructions.
```

For HDFS inputs the message shows the expected `/bda/...` path. The checks do not
change any data-processing logic; they only fail earlier and with a clearer
message.

| Notebook | Inputs checked |
|---|---|
| `phase2_cleaning_eda.ipynb` | `/bda/raw/flights/flights.csv`, `/bda/raw/airlines/airlines.csv`, `/bda/raw/airports/airports.csv` |
| `phase3_performance.ipynb` | Local `work/data/flights.csv`, `work/phase3/flights_10.csv`, `work/phase3/flights_50.csv`; HDFS copies; `/bda/out/mr_100` |
| `phase4_mllib.ipynb` | `/bda/clean/flights_completed` (created by Phase 2) |

## 8. Quick checklist

- [ ] `bda/work/data/flights.csv` exists and is about 565 MiB.
- [ ] `bda/work/data/airlines.csv` and `bda/work/data/airports.csv` exist.
- [ ] `bda/work/phase3/flights_10.csv` and `flights_50.csv` exist.
- [ ] All five files are present under `/bda/raw` and `/bda/samples` in HDFS.
- [ ] `git status` does not show any of the three large CSVs as staged or
      modified.
- [ ] The notebooks start without a missing-dataset error.
