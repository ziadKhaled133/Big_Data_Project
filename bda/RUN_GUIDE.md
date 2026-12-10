# Run Guide: Big Data Analytics Final Project

> **Repository note:** this guide describes the original `submission/` layout.
> In this GitHub repository the notebooks and scripts are already under
> `bda/work/`, and the large datasets are not committed. See the root
> [`README.md`](../README.md) and
> [`docs/DATASET_SETUP.md`](../docs/DATASET_SETUP.md) for the dataset download and
> setup instructions that match this repository.

This guide takes you from an empty folder to all results, step by step. Do the steps in order. Each step ends with a "Check" so you know it worked.

## Before you start

- Windows with Docker Desktop installed (WSL 2 backend), and Docker Desktop is running.
- About 8 GB of RAM available to WSL 2 and about 5 GB of free disk space.
- Internet access for the first build.
- A Kaggle account (the dataset download needs a login).

## Step 1: Prepare the project folder

1. Put all submission files in one folder, for example `bda`. It must contain `Dockerfile`, `docker-compose.yml`, `start.sh`, `conf/`, `notebooks/` and `scripts/`.
2. Open PowerShell in that folder and create the work folders and copy the files:

   ```
   mkdir work\data
   mkdir work\phase3
   copy notebooks\*.ipynb work\
   copy scripts\* work\phase3\
   ```

Check: `work\` contains the three notebooks, `work\phase3\` contains `mapper.py`, `combiner.py`, `reducer.py` and `run_mr.sh`.

## Step 2: Download the dataset

1. Open https://www.kaggle.com/datasets/usdot/flight-delays?resource=download and download the data (login needed).
2. Unzip it and put `flights.csv`, `airlines.csv` and `airports.csv` in `work\data\`.

Check: `flights.csv` is 592,406,591 bytes (about 565 MiB).

## Step 3: Build and start the container

In PowerShell, in the project folder:

```
docker compose up -d --build
```

The first build takes about 13 minutes (the Hadoop download is the slow part).

Check: the command ends with the container `bigdata` started. These pages open in your browser:

- Jupyter: http://localhost:8888 (no token)
- HDFS web page: http://localhost:9870

## Step 4: Open a terminal inside the container

```
docker exec -it bigdata bash
```

All commands in Steps 5 and 7 are typed in this terminal.

## Step 5: Upload the data to HDFS

```
hdfs dfs -mkdir -p /bda/raw/flights /bda/raw/airlines /bda/raw/airports
hdfs dfs -put /work/data/flights.csv /bda/raw/flights/
hdfs dfs -put /work/data/airlines.csv /bda/raw/airlines/
hdfs dfs -put /work/data/airports.csv /bda/raw/airports/
```

Verify:

```
hdfs dfs -ls -R -h /bda
hdfs fsck /bda/raw/flights/flights.csv -files -blocks
```

Check: `flights.csv` is listed as 565.0 M, and `fsck` shows 5 blocks, replication 1 and status HEALTHY.

## Step 6: Phase 2 (cleaning and exploratory analysis)

1. In Jupyter (http://localhost:8888) open `phase2_cleaning_eda.ipynb`.
2. Run all cells from top to bottom (Run menu, Run All Cells). The first Spark cell may take about a minute.
3. When it finishes, shut down the kernel (Kernel menu, Shut Down Kernel).

Check:
- The notebook prints 5,819,079 rows, then 89,884 cancelled and 5,714,008 completed flights.
- In the container terminal, `hdfs dfs -ls /bda/clean` lists `flights_completed` and `flights_cancelled`.
- `work\figures\` contains `q1_airline.png`, `q2_hour.png`, `q2_month.png`, `q4_cancel.png` and `delay_hist.png`.

## Step 7: Phase 3 (MapReduce, PySpark and Pandas comparison)

### 7a. Hadoop MapReduce (in the container terminal)

```
cd /work/phase3
chmod +x run_mr.sh
```

Optional quick test of the scripts without Hadoop (prints 14 lines, one per airline):

```
head -n 200000 /work/data/flights.csv | python3 mapper.py | sort | python3 combiner.py | python3 reducer.py
```

Create the 10% and 50% samples (seed 42, header kept):

```
awk 'BEGIN{srand(42)} NR==1 || rand()<0.10' /work/data/flights.csv > /work/phase3/flights_10.csv
awk 'BEGIN{srand(42)} NR==1 || rand()<0.50' /work/data/flights.csv > /work/phase3/flights_50.csv
```

Upload them to HDFS:

```
hdfs dfs -mkdir -p /bda/samples/s10 /bda/samples/s50 /bda/out
hdfs dfs -put /work/phase3/flights_10.csv /bda/samples/s10/
hdfs dfs -put /work/phase3/flights_50.csv /bda/samples/s50/
```

Run the job for each size. Each call runs it 3 times and prints the time of each run:

```
./run_mr.sh 10 /bda/samples/s10/flights_10.csv
./run_mr.sh 50 /bda/samples/s50/flights_50.csv
./run_mr.sh 100 /bda/raw/flights/flights.csv
```

Check: nine lines like `mapreduce 100 run 1: 18.xx seconds` in total, and nine log files `mr_<10|50|100>_run<1|2|3>.log` in `work\phase3\`. Open one log and look for the line `Job ... completed successfully`. Run the 100 case before Step 7b, because the notebook reads its result from `/bda/out/mr_100`.

### 7b. The comparison notebook

1. Make sure no other notebook kernel is running (this notebook must run alone for fair timing).
2. Open `phase3_performance.ipynb` and run all cells from top to bottom.
3. When it finishes, shut down the kernel.

Check:
- The notebook prints `Pandas matches MapReduce: True`, `PySpark RDD matches MapReduce: True` and `PySpark DataFrame matches MapReduce: True`.
- The summary table shows average seconds close to: Hadoop 5.43 / 11.16 / 18.43, Pandas 0.95 / 4.34 / 8.53, RDD 1.05 / 3.79 / 17.03, DataFrame 0.74 / 1.59 / 2.48 (for 10% / 50% / 100%). Your numbers will differ somewhat, because timings depend on the machine.
- `work\figures\p3_timing.png`, `work\phase3\timings_all_runs.csv` and `work\phase3\timings_summary.csv` exist.

Note: the Hadoop times in this notebook are written in its first code cell (from the original runs); they are not read from your new logs. Edit that cell if you want your own Hadoop times in the table.

## Step 8: Phase 4 (MLlib machine learning)

1. Open `phase4_mllib.ipynb` and run all cells from top to bottom. It reads `/bda/clean/flights_completed`, so Step 6 must be done first.
2. When it finishes, shut down the kernel.

Check:
- It prints Logistic Regression and Random Forest training times and a results table. Expected AUC: about 0.639 (Logistic Regression) and 0.647 (Random Forest).
- `work\figures\p4_model_comparison.png` and `work\figures\p4_feature_importance.png` exist.

## Stopping and starting again

Run on Windows in the project folder:

```
docker compose stop                 # stop (HDFS data is kept)
docker compose start                # start again
docker compose logs --tail 30       # show recent logs
```

Never run `docker compose down -v`. It deletes the HDFS data volume, and you would have to redo Steps 5 to 8.

## If something goes wrong

| Problem | What to do |
|---|---|
| `Dockerfile` was created as a folder | Delete it and create a plain file named exactly `Dockerfile` (no extension). |
| `start.sh` does not run | Save it with LF line endings (not Windows CRLF). The Dockerfile also fixes this with `sed`. |
| Out of memory, or Docker is killed | Set the WSL memory limit in `C:\Users\<user>\.wslconfig`, run `wsl --shutdown`, then start Docker Desktop again. Also make sure only one notebook kernel is running. |
| First Spark cell is very slow | Wait; the first Spark session can take about a minute. |
| Random Forest runs out of memory | In `phase4_mllib.ipynb`, lower `SAMPLE_FRACTION` (0.3) or `numTrees` (50), then run it again. |
| Phase 3 correctness cell fails | Run `./run_mr.sh 100 /bda/raw/flights/flights.csv` first (Step 7a). |
