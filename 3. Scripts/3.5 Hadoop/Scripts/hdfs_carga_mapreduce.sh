#!/bin/bash
# =====================================================================
# EventoPe | Hadoop | hdfs_carga_mapreduce.sh  (se ejecuta DENTRO de namenode)
# 1) Crea el Data Lake en HDFS:  /datalake/{raw,curated,analytics}
# 2) Carga los extractos de PostgreSQL, Oracle, MongoDB y Cassandra
# 3) Ejecuta 2 trabajos MapReduce (Hadoop Streaming) que integran los motores:
#    J1: lecturas de QR por motor y resultado (PostgreSQL + MongoDB + Cassandra)
#    J2: ventas por motor y macro-region       (PostgreSQL + Oracle)
# =====================================================================
set -u
export HADOOP_HOME=${HADOOP_HOME:-/opt/hadoop}   # docker exec no hereda HADOOP_HOME
LOCAL=/tmp/datalake
STREAMING=$(ls $HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar | head -1)
date
hdfs dfsadmin -safemode wait

echo "=== 1) Estructura del Data Lake ==="
hdfs dfs -rm -r -f -skipTrash /datalake > /dev/null 2>&1
for m in postgresql oracle mongodb cassandra; do hdfs dfs -mkdir -p /datalake/raw/$m; done
hdfs dfs -mkdir -p /datalake/curated/accesos /datalake/curated/ventas /datalake/analytics

echo "=== 2) Carga de extractos (hdfs dfs -put) ==="
for m in postgresql oracle mongodb cassandra; do
  hdfs dfs -put -f $LOCAL/raw/$m/* /datalake/raw/$m/
done
hdfs dfs -put -f $LOCAL/curated/accesos/* /datalake/curated/accesos/
hdfs dfs -put -f $LOCAL/curated/ventas/*  /datalake/curated/ventas/
hdfs dfs -ls -R /datalake
echo "--- Tamano por zona y motor ---"
hdfs dfs -du -h /datalake/raw /datalake/curated
echo "--- Estado del cluster HDFS ---"
hdfs dfsadmin -report | head -20

ejecutar() { # $1 nombre  $2 entrada  $3 salida
  echo
  echo "=== MapReduce $1 ==="
  hdfs dfs -rm -r -f -skipTrash $3 > /dev/null 2>&1
  local t0=$(date +%s)
  hadoop jar $STREAMING \
    -D mapreduce.job.name="EventoPe-$1" \
    -D mapreduce.job.reduces=1 \
    -files /tmp/mr/mapper.sh,/tmp/mr/reducer.sh \
    -mapper "bash mapper.sh" -reducer "bash reducer.sh" \
    -input $2 -output $3 2>&1 | grep -E 'Running job|completed successfully|Map input records|Map output records|Reduce output records|ERROR'
  echo "Duracion del trabajo: $(( $(date +%s) - t0 )) s"
  echo "--- Resultado ($3): clave | cantidad | suma | promedio ---"
  hdfs dfs -cat $3/part-* | sort
}

ejecutar "J1_accesos_por_motor_resultado" /datalake/curated/accesos /datalake/analytics/accesos_por_motor_resultado
ejecutar "J2_ventas_por_motor_region"     /datalake/curated/ventas  /datalake/analytics/ventas_por_motor_region

echo
echo "=== Trabajos registrados en YARN ==="
yarn application -list -appStates FINISHED 2>/dev/null | tail -5
date
echo "=== FIN: integracion de las 4 bases en Hadoop verificada ==="
