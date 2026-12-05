# =====================================================================
# EventoPe | Ejecutar_5_Hadoop_ETL.ps1
# Requiere que ya se hayan ejecutado los runners 1 a 4 y que esten encendidos:
#   pg-primary, pg-replica2, oracle-xe, mongo1..3, cass1, cass2
# (se pueden apagar pg-nodo-*, cfg1, shard-*, mongos para ahorrar memoria).
# 1) ETL PostgreSQL -> Oracle   2) Exportacion de las 4 bases
# 3) Data Lake en HDFS + MapReduce. Evidencias en "5. Evidencias\5_Hadoop_ETL".
# Uso: powershell -ExecutionPolicy Bypass -File .\Ejecutar_5_Hadoop_ETL.ps1
# =====================================================================
. (Join-Path $PSScriptRoot '_comun.ps1')
Initialize-Evidencia '5_Hadoop_ETL'

Write-Titulo 'ETL incremental PostgreSQL (replica 2) -> Oracle'
& (Join-Path $PSScriptRoot '3.6 Integracion_ETL\Ejecutar_ETL.ps1') *>&1 | ForEach-Object { "$_" } |
  Tee-Object -FilePath (Join-Path $script:DirEvid '01_ETL_PostgreSQL_Oracle.log')

$h = Join-Path $PSScriptRoot '3.5 Hadoop'
Write-Titulo 'docker compose up -d (Hadoop)'
docker compose -f (Join-Path $h 'docker\docker-compose.yml') up -d
Wait-Hasta 'HDFS fuera de modo seguro' {
  docker exec namenode hdfs dfsadmin -safemode get 2>$null | Select-String -Quiet 'OFF'
} 300 | Out-Null

Write-Titulo 'Exportacion de PostgreSQL, Oracle, MongoDB y Cassandra'
& (Join-Path $h 'Scripts\1. Exportar_fuentes.ps1') *>&1 | ForEach-Object { "$_" } |
  Tee-Object -FilePath (Join-Path $script:DirEvid '02_Exportar_fuentes.log')

Write-Titulo 'Carga a HDFS y trabajos MapReduce'
& (Join-Path $h 'Scripts\2. Cargar_HDFS_MapReduce.ps1') *>&1 | ForEach-Object { "$_" } |
  Tee-Object -FilePath (Join-Path $script:DirEvid '03_HDFS_MapReduce.log')

Write-Host "`nInterfaces web para capturas: HDFS http://localhost:9870 (Utilities > Browse > /datalake)  |  YARN http://localhost:8088" -ForegroundColor Green
Write-Host "Listo. Evidencias en: $script:DirEvid" -ForegroundColor Green
