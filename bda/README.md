# Big Data Analytics Final Project: Flight Delays and Cancellations (2015)

> **Repository note:** this document describes the original `submission/`
> layout. In this GitHub repository the notebooks and scripts are already under
> `bda/work/`, and the large datasets are not committed. See the root
> [`README.md`](../README.md) and [`docs/DATASET_SETUP.md`](../docs/DATASET_SETUP.md)
> for the dataset download and setup instructions that match this repository.

## 1. Summary

This project builds an end-to-end Big Data pipeline for the Kaggle dataset "2015 Flight Delays and Cancellations" (published by usdot, 5,819,079 US domestic flights). The data is stored in HDFS, cleaned and explored with PySpark and Spark SQL, and used for a performance comparison of Hadoop MapReduce (Hadoop Streaming), PySpark RDD, PySpark DataFrame and Pandas on the same task (average arrival delay per airline). A last phase trains two Spark MLlib models (Logistic Regression and Random Forest) to predict, before departure, whether a flight arrives more than 15 minutes late. Everything runs in one Docker container (Hadoop 3.3.6, PySpark 3.5.1, JupyterLab).

## 2. Folder structure of the submission

```
submission/
  README.md
  report.pdf
  requirements.txt
  Dockerfile
  docker-compose.yml
  start.sh
  conf/
    core-site.xml
    hdfs-site.xml
  notebooks/
    phase2_cleaning_eda.ipynb
    phase3_performance.ipynb
    phase4_mllib.ipynb
  scripts/
    mapper.py
    combiner.py
    reducer.py
    run_mr.sh
  logs/
    mr_10_run1.log ... mr_100_run3.log      (Hadoop logs of the 9 timed runs)
    (outputs of the HDFS commands)
```

| File | Purpose |
|---|---|
| report.pdf | The final project report. |
| requirements.txt | Python libraries of the project (pyspark, pandas, numpy, matplotlib, seaborn, jupyterlab). |
| Dockerfile | Builds the image: Java 11, Hadoop 3.3.6, Python 3 and the Python libraries. |
| docker-compose.yml | Starts the container named `bigdata`, opens the ports and mounts the folders (see Section 4). |
| start.sh | Runs when the container starts: formats HDFS on the first run, starts the HDFS namenode and datanode, then starts JupyterLab. |
| conf/core-site.xml | Sets the default file system to `hdfs://localhost:9000`. |
| conf/hdfs-site.xml | Sets replication factor 1 and the HDFS storage folders (`/data/nn`, `/data/dn`). |
| notebooks/phase2_cleaning_eda.ipynb | Phase 2: data quality checks, cleaning, feature engineering, Spark SQL analysis and charts. |
| notebooks/phase3_performance.ipynb | Phase 3: Pandas, PySpark RDD and PySpark DataFrame implementations, timing, correctness check and timing chart. |
| notebooks/phase4_mllib.ipynb | Phase 4: MLlib classification (Logistic Regression and Random Forest). |
| scripts/mapper.py, combiner.py, reducer.py | Hadoop Streaming mapper, combiner and reducer (average arrival delay per airline). |
| scripts/run_mr.sh | Runs the Hadoop Streaming job three times for one input and prints the time of each run. |
| logs/ | Hadoop logs of the 9 timed MapReduce runs (10%, 50%, 100% of the data, 3 runs each) and the outputs of the HDFS commands. |

## 3. Requirements

- Windows with Docker Desktop (WSL 2 backend).
- About 8 GB of RAM available to WSL 2 (the project was run with the default of 7.7 GB).
- About 5 GB of free disk space.
- Internet access for the first build (the image downloads Hadoop and the Python libraries).
- Python libraries are listed in `requirements.txt` (pyspark 3.5.1, pandas, numpy, matplotlib, seaborn, jupyterlab). Java 11 and Hadoop 3.3.6 are installed by the Dockerfile. Nothing has to be installed on the Windows host except Docker Desktop, because everything runs inside the container.

## 4. Setup

All commands in steps 1 to 3 are run in PowerShell in the folder that contains `docker-compose.yml` (the project folder).

1. Prepare the folders. The container mounts the folder `work` as `/work`, and JupyterLab opens in `/work`, so the notebooks and scripts must be copied there:

   ```
   mkdir work\data
   mkdir work\phase3
   copy notebooks\*.ipynb work\
   copy scripts\* work\phase3\
   ```

   The scripts must be in `work\phase3` because `run_mr.sh` refers to `/work/phase3/mapper.py`, `combiner.py` and `reducer.py`, and the notebooks use `/work/phase3` and `/work/data`.

2. Download the dataset manually from Kaggle (a Kaggle login is needed):
   https://www.kaggle.com/datasets/usdot/flight-delays?resource=download
   Put `flights.csv`, `airlines.csv` and `airports.csv` in `work\data\`.

3. Build and start the container:

   ```
   docker compose up -d --build
   ```

   The first build takes about 13 minutes. The slowest step is the Hadoop download. Later builds are faster because Docker caches finished steps.

4. Open the web pages (all bound to localhost only):
   - Jupyter: http://localhost:8888 (no token or password)
   - HDFS web page: http://localhost:9870
   - Spark web page: http://localhost:4040 (only available while a Spark session is running)

5. Open a terminal inside the container:

   ```
   docker exec -it bigdata bash
   ```

   The next commands are run in this terminal.

6. Upload the data to HDFS:

   ```
   hdfs dfs -mkdir -p /bda/raw/flights /bda/raw/airlines /bda/raw/airports
   hdfs dfs -put /work/data/flights.csv /bda/raw/flights/
   hdfs dfs -put /work/data/airlines.csv /bda/raw/airlines/
   hdfs dfs -put /work/data/airports.csv /bda/raw/airports/
   ```

7. Verify the upload:

   ```
   hdfs dfs -ls -R -h /bda
   hdfs fsck /bda/raw/flights/flights.csv -files -blocks
   ```

   Expected: `flights.csv` is 592,406,591 bytes (shown as 565.0 M), stored as 5 blocks (four of 134,217,728 bytes and one of 55,535,679 bytes), replication 1, status HEALTHY.

## 5. How to run each phase

Run the phases in this order. Shut down each notebook's kernel before opening the next one (in JupyterLab: Kernel menu, Shut Down Kernel), because every notebook starts its own Spark session with 4 GB of driver memory and the container has limited memory. Each notebook ends with `spark.stop()`, so run it to the end.

**Never run `docker compose down -v`.** It deletes the Docker volume that holds the HDFS data.

### Phase 2: cleaning and exploratory analysis

Open `phase2_cleaning_eda.ipynb` in Jupyter and run it top to bottom.

- Reads: `/bda/raw` (HDFS).
- Writes: cleaned Parquet tables to `/bda/clean/flights_completed` and `/bda/clean/flights_cancelled` (HDFS).
- Saves the charts as PNG files in `work/figures/` (`q1_airline.png`, `q2_hour.png`, `q2_month.png`, `q4_cancel.png`, `delay_hist.png`).

Check the result in the container terminal with `hdfs dfs -ls /bda/clean`.

### Phase 3: MapReduce, PySpark and Pandas comparison

Run these commands in the container terminal.

1. Go to the scripts folder and make the script executable:

   ```
   cd /work/phase3
   chmod +x run_mr.sh
   ```

2. Optional test of the scripts without Hadoop (should print 14 lines, one per airline):

   ```
   head -n 200000 /work/data/flights.csv | python3 mapper.py | sort | python3 combiner.py | python3 reducer.py
   ```

3. Create the 10% and 50% samples (random seed 42, the header line is kept):

   ```
   awk 'BEGIN{srand(42)} NR==1 || rand()<0.10' /work/data/flights.csv > /work/phase3/flights_10.csv
   awk 'BEGIN{srand(42)} NR==1 || rand()<0.50' /work/data/flights.csv > /work/phase3/flights_50.csv
   ```

4. Upload the samples to HDFS:

   ```
   hdfs dfs -mkdir -p /bda/samples/s10 /bda/samples/s50 /bda/out
   hdfs dfs -put /work/phase3/flights_10.csv /bda/samples/s10/
   hdfs dfs -put /work/phase3/flights_50.csv /bda/samples/s50/
   ```

5. Run the Hadoop Streaming job for each input size. The first argument is a label (10, 50 or 100), the second is the HDFS input path. Each call runs the job three times, prints the time of each run, and writes one log per run to `/work/phase3/mr_<label>_run<N>.log`:

   ```
   ./run_mr.sh 10 /bda/samples/s10/flights_10.csv
   ./run_mr.sh 50 /bda/samples/s50/flights_50.csv
   ./run_mr.sh 100 /bda/raw/flights/flights.csv
   ```

   Run the 100 case last, or at least run it before the notebook: the notebook's correctness check reads the MapReduce result from `/bda/out/mr_100`. The script deletes the output folder `/bda/out/mr_<label>` before each run. Hadoop runs in local mode (no YARN) and reads and writes HDFS.

6. Open `phase3_performance.ipynb` and run it top to bottom. It runs Pandas, starts Spark and runs the PySpark RDD and DataFrame versions (after one unrecorded warm-up run each), compares all results with the MapReduce output, writes `timings_all_runs.csv` and `timings_summary.csv` to `work/phase3/`, and saves `work/figures/p3_timing.png`.

   - Run this notebook alone, with no other notebook kernel running, so the timings are fair.
   - The Hadoop times in this notebook are written into the first code cell (the values measured earlier with `run_mr.sh`). They are not read from the logs. If you want the notebook to use your own run times, edit the `Hadoop times measured earlier` part of that cell.

### Phase 4: machine learning with MLlib

Open `phase4_mllib.ipynb` and run it top to bottom.

- Reads `/bda/clean/flights_completed` (so Phase 2 must have been run).
- Uses a random 30% sample (`SAMPLE_FRACTION = 0.3`, seed 42) and an 80/20 train and test split.
- Trains Logistic Regression and Random Forest, prints the metrics, confusion matrices and feature importances, and saves `work/figures/p4_model_comparison.png` and `work/figures/p4_feature_importance.png`.

## 6. Useful commands

Run these on the Windows host in the project folder:

```
docker compose stop                    # stop the container (the HDFS data is kept)
docker compose start                   # start it again
docker compose logs --tail 30          # show the last 30 log lines
docker exec -it bigdata bash           # open a terminal in the container
```

## 7. Expected results

Timings depend on the machine, so your numbers will differ somewhat. The data counts and the model results should match.

- `flights.csv`: 5,819,079 rows.
- Cleaning: 5,714,008 completed flights and 89,884 cancelled flights.
- MapReduce, PySpark RDD, PySpark DataFrame and Pandas give identical results (the notebook prints `matches MapReduce: True` for the three others).
- Average execution time in seconds:

| Method | 10% | 50% | 100% |
|---|---|---|---|
| Hadoop MapReduce | 5.43 | 11.16 | 18.43 |
| Pandas | 0.95 | 4.34 | 8.53 |
| PySpark RDD | 1.05 | 3.79 | 17.03 |
| PySpark DataFrame | 0.74 | 1.59 | 2.48 |

- MLlib (test set): Logistic Regression AUC 0.639, Random Forest AUC 0.647.

## 8. Known notes and limitations

- Single node: one HDFS datanode with replication factor 1 (no fault tolerance).
- Hadoop MapReduce runs in local mode and Spark runs in local mode (no YARN, no cluster), so the performance comparison does not describe a real cluster.
- All October flights have numeric airport IDs instead of 3-letter codes and cannot be joined with `airports.csv`, so the airport and route results cover 11 months. The analyses that do not use airport codes cover all 12 months.
- The machine learning part uses a 30% sample, one train and test split and fixed parameters.
- Jupyter runs without a token or password. It is bound to localhost only and should not be exposed to a network.

## 9. Troubleshooting

- **Dockerfile created as a folder:** `Dockerfile` must be a plain file with no extension. Delete the folder and create a file named exactly `Dockerfile`.
- **start.sh does not run in the container:** shell scripts need LF line endings, not Windows CRLF. Save `start.sh` with LF endings. The Dockerfile also removes the carriage returns with `sed`.
- **Not enough memory:** Docker Desktop with WSL 2 has no memory slider. Set the limit in `C:\Users\<user>\.wslconfig`, then run `wsl --shutdown` and start Docker Desktop again.
- **The first Spark cell takes a long time:** the first Spark session in a notebook can take about a minute to start. Wait for it to finish.
- **Out of memory in the Random Forest:** in `phase4_mllib.ipynb`, lower `SAMPLE_FRACTION` or lower `numTrees` (set to 50 in the notebook), then run it again.
