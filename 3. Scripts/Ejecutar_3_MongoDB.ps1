# =====================================================================
# EventoPe | Ejecutar_3_MongoDB.ps1
# 1) Replica set rs0 (mongo1/2/3, autenticacion keyFile) + todos los scripts.
# 2) Cluster fragmentado (cfg1 + shard-lima + shard-regiones + mongos).
# Evidencias en "5. Evidencias\3_MongoDB"; respaldos en "4. Backups\mongodb".
# Uso: powershell -ExecutionPolicy Bypass -File .\Ejecutar_3_MongoDB.ps1 [-SinSharding]
# =====================================================================
param([switch]$SinSharding)
. (Join-Path $PSScriptRoot '_comun.ps1')
Initialize-Evidencia '3_MongoDB'
$dir = Join-Path $PSScriptRoot '3.3 MongoDB'
$URI = "'mongodb://admin:Admin_2026@mongo1:27017,mongo2:27017,mongo3:27017/?replicaSet=rs0&authSource=admin'"

Write-Titulo 'docker compose up -d (replica set)'
docker compose -f (Join-Path $dir 'Replicacion\Scripts\docker-compose.yml') up -d
Wait-Hasta 'mongo1 responde' { docker exec mongo1 mongosh --quiet --eval 'db.adminCommand({ping:1}).ok' 2>$null | Select-String -Quiet '1' } | Out-Null

Initialize-Contenedor mongo1
Copy-Script mongo1 (Join-Path $dir 'Replicacion\Scripts\1. Iniciar_ReplicaSet.js')   'r1.js'
Copy-Script mongo1 (Join-Path $dir 'Replicacion\Scripts\2. Verificar_Replicacion.js') 'r2.js'
$mapa = [ordered]@{
  '01.js' = '1. Base_datos_Colecciones.js'; '02.js' = '2. Indices.js'
  '03.js' = '3. Funciones.js';              '04.js' = '4. Usuarios.js'
  '05.js' = '5. Data.js';                   '06.js' = '6. Consultas.js'
  '07.sh' = '7. Backups_Restore.sh';        '08.js' = '8. Pruebas_Indices.js'
}
foreach ($k in $mapa.Keys) { Copy-Script mongo1 (Join-Path $dir ('Scripts\' + $mapa[$k])) $k }

Invoke-Paso mongo1 'mongosh --quiet /tmp/s/r1.js' 'R1_Iniciar_ReplicaSet.log'
Wait-Hasta 'primario elegido en rs0' {
  docker exec mongo1 mongosh --quiet -u admin -p Admin_2026 --authenticationDatabase admin --eval 'rs.isMaster().ismaster' 2>$null | Select-String -Quiet 'true'
} 180 | Out-Null
$ms = "mongosh $URI --quiet"
Invoke-Paso mongo1 "$ms /tmp/s/01.js" '01_Base_datos_Colecciones.log'
Invoke-Paso mongo1 "$ms /tmp/s/02.js" '02_Indices.log'
Invoke-Paso mongo1 "$ms /tmp/s/05.js" '05_Data.log'
Invoke-Paso mongo1 "$ms /tmp/s/04.js" '04_Usuarios_login.log'
Invoke-Paso mongo1 "$ms /tmp/s/03.js" '03_Funciones_transacciones.log'
Invoke-Paso mongo1 "$ms /tmp/s/06.js" '06_Consultas_negocio.log'
Invoke-Paso mongo1 "$ms /tmp/s/08.js" '08_Pruebas_Indices_explain.log'
Invoke-Paso mongo1 "$ms /tmp/s/r2.js" 'R2_Verificar_Replicacion.log'
Invoke-Paso mongo1 'bash /tmp/s/07.sh' '07_Backups_Restore.log'
Copy-Respaldos mongo1 /backups/mongodb mongodb

if (-not $SinSharding) {
  Write-Titulo 'docker compose up -d (cluster fragmentado por zonas)'
  docker compose -f (Join-Path $dir 'Fragmentacion\Scripts\docker-compose.yml') up -d
  Wait-Hasta 'cfg1 responde' { docker exec cfg1 mongosh --quiet --eval 'db.adminCommand({ping:1}).ok' 2>$null | Select-String -Quiet '1' } | Out-Null
  Initialize-Contenedor cfg1
  Initialize-Contenedor mongos
  Copy-Script cfg1   (Join-Path $dir 'Fragmentacion\Scripts\1. Iniciar_Sharding.js')     'f1.js'
  Copy-Script mongos (Join-Path $dir 'Fragmentacion\Scripts\2. Fragmentacion_Zonas.js')  'f2.js'
  Invoke-Paso cfg1 'mongosh --quiet /tmp/s/f1.js' 'F1_Iniciar_Sharding.log'
  Wait-Hasta 'mongos responde' { docker exec mongos mongosh --quiet --eval 'db.adminCommand({ping:1}).ok' 2>$null | Select-String -Quiet '1' } | Out-Null
  Invoke-Paso mongos 'mongosh --quiet /tmp/s/f2.js' 'F2_Fragmentacion_Zonas.log'
}

Write-Titulo 'RESUMEN de indices (ANTES / DESPUES / MEJORA) -> copiar al informe'
Select-String -Path (Join-Path $script:DirEvid '08_Pruebas_Indices_explain.log') -Pattern 'idx_|Mejora|MEJORA' | Select-Object -Last 12 | ForEach-Object { Write-Host "    $($_.Line)" }
Write-Host "`nListo. Evidencias en: $script:DirEvid" -ForegroundColor Green
