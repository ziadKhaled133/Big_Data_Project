#!/bin/bash
mkdir -p /data/nn /data/dn
[ -d /data/nn/current ] || hdfs namenode -format -force
hdfs --daemon start namenode
hdfs --daemon start datanode
exec jupyter lab --ip=0.0.0.0 --port=8888 --no-browser --allow-root \
  --ServerApp.token='' --notebook-dir=/work