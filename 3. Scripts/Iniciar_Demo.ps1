# =====================================================================
# EventoPe | Iniciar_Demo.ps1
# Enciende los motores ya creados para la sustentacion (no borra datos).
# HDFS de la imagen apache/hadoop guarda los datos en /tmp del contenedor,
# por eso Hadoop se recrea y se vuelve a cargar el Data Lake (~2 min).
# Uso: powershell -ExecutionPolicy Bypass -File ".\3. Scripts\Iniciar_Demo.ps1"
# =====================================================================
$ErrorActionPreference = 'Continue'
$h = Join-Path $PSScriptRoot '3.5 Hadoop'

Write-Host '1) Encendiendo PostgreSQL, Oracle, MongoDB y Cassandra...' -ForegroundColor Cyan
docker start pg-primary pg-replica2 oracle-xe mongo1 mongo2 mongo3 cass1 cass2 | Out-Null

Write-Host '2) Recreando Hadoop (HDFS + YARN)...' -ForegroundColor Cyan
docker compose -f (Join-Path $h 'docker\docker-compose.yml') down 2>$null | Out-Null
docker compose -f (Join-Path $h 'docker\docker-compose.yml') up -d 2>$null | Out-Null
for ($i = 0; $i -lt 60; $i++) {
  if (docker exec namenode hdfs dfsadmin -safemode get 2>$null | Select-String -Quiet 'OFF') { break }
  Start-Sleep 5
}

Write-Host '3) Cargando el Data Lake en HDFS y ejecutando MapReduce...' -ForegroundColor Cyan
& (Join-Path $h 'Scripts\2. Cargar_HDFS_MapReduce.ps1') *>&1 | ForEach-Object { "$_" } | Select-Object -Last 12

Write-Host '4) Esperando que Oracle y Cassandra esten listos...' -ForegroundColor Cyan
for ($i = 0; $i -lt 60; $i++) {
  $ok = (docker inspect -f '{{.State.Health.Status}}' oracle-xe cass1 cass2) -notcontains 'starting'
  if ($ok) { break }; Start-Sleep 5
}
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
Write-Host "`nListo. DBeaver: PostgreSQL y Oracle | Compass: MongoDB | cqlsh: Cassandra | http://localhost:9870 y http://localhost:8088: Hadoop" -ForegroundColor Green
