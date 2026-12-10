#!/bin/bash
# usage: ./run_mr.sh <label> <hdfs input path>
label=$1; input=$2
for run in 1 2 3; do
  hdfs dfs -rm -r -f /bda/out/mr_${label} > /dev/null 2>&1
  start=$(date +%s.%N)
  hadoop jar /opt/hadoop/share/hadoop/tools/lib/hadoop-streaming-3.3.6.jar \
    -mapper "python3 /work/phase3/mapper.py" \
    -combiner "python3 /work/phase3/combiner.py" \
    -reducer "python3 /work/phase3/reducer.py" \
    -input $input -output /bda/out/mr_${label} > /work/phase3/mr_${label}_run${run}.log 2>&1
  end=$(date +%s.%N)
  echo "mapreduce $label run $run: $(awk "BEGIN{print $end - $start}") seconds"
done
