FROM eclipse-temurin:11-jdk-jammy

RUN apt-get update && apt-get install -y python3 python3-pip curl procps \
    && ln -s /usr/bin/python3 /usr/bin/python && rm -rf /var/lib/apt/lists/*

ENV HADOOP_VERSION=3.3.6
RUN curl -fsSL https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz \
    | tar -xz -C /opt && mv /opt/hadoop-${HADOOP_VERSION} /opt/hadoop

ENV HADOOP_HOME=/opt/hadoop
ENV HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
ENV PATH=$PATH:/opt/hadoop/bin:/opt/hadoop/sbin
ENV HDFS_NAMENODE_USER=root HDFS_DATANODE_USER=root HDFS_SECONDARYNAMENODE_USER=root

RUN pip3 install pyspark==3.5.1 jupyterlab pandas numpy matplotlib seaborn

COPY conf/ /opt/hadoop/etc/hadoop/
COPY start.sh /start.sh
RUN sed -i 's/\r$//' /start.sh && chmod +x /start.sh

WORKDIR /work
CMD ["/start.sh"]