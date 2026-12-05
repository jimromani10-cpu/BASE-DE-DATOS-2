# =====================================================================
# EventoPe | Ejecutar_4_Cassandra.ps1
# Levanta 2 nodos (dc_lima / dc_regiones), ejecuta los scripts CQL, las
# pruebas de indices (TRACING), respaldo/restauracion y la prueba de
# replicacion con caida de un datacenter.
# Evidencias en "5. Evidencias\4_Cassandra"; respaldos en "4. Backups\cassandra".
# Uso: powershell -ExecutionPolicy Bypass -File .\Ejecutar_4_Cassandra.ps1
# =====================================================================
. (Join-Path $PSScriptRoot '_comun.ps1')
Initialize-Evidencia '4_Cassandra'
$dir = Join-Path $PSScriptRoot '3.4 Cassandra'

Write-Titulo 'docker compose up -d (cass2 inicia cuando cass1 esta sano)'
docker compose -f (Join-Path $dir 'docker\docker-compose.yml') up -d
Wait-Hasta 'los 2 nodos en estado UN (Up/Normal)' {
  ((docker exec cass1 nodetool status 2>$null) | Select-String '^UN').Count -ge 2
} 900 | Out-Null
Wait-Hasta 'CQL disponible con autenticacion' {
  docker exec cass1 cqlsh localhost -u cassandra -p cassandra -e 'SELECT release_version FROM system.local;' 2>$null | Select-String -Quiet '4\.1'
} 300 | Out-Null

Initialize-Contenedor cass1
$mapa = [ordered]@{
  '01.cql' = '1. Keyspace.cql';   '02.cql' = '2. Tablas.cql'
  '03.cql' = '3. Indices.cql';    '04.cql' = '4. Funciones_UDF_UDA.cql'
  '05.cql' = '5. Usuarios.cql';   '06.cql' = '6. Data.cql'
  '07.cql' = '7. Consultas.cql';  '08.sh'  = '8. Pruebas_Indices.sh'
  '09.sh'  = '9. Backups_Restore.sh'
}
foreach ($k in $mapa.Keys) { Copy-Script cass1 (Join-Path $dir ('Scripts\' + $mapa[$k])) $k }
Copy-Script cass1 (Join-Path $dir 'Fragmentacion\Scripts\1. Fragmentacion_por_token.cql') 'f1.cql'

$cf = 'cqlsh localhost -u cassandra -p cassandra --request-timeout=300 -f'
Invoke-Paso cass1 "$cf /tmp/s/01.cql; nodetool repair -full system_auth" '01_Keyspace.log'
Invoke-Paso cass1 "$cf /tmp/s/02.cql" '02_Tablas.log'
Invoke-Paso cass1 "$cf /tmp/s/03.cql" '03_Indices.log'
Invoke-Paso cass1 "$cf /tmp/s/04.cql" '04_Funciones_UDF_UDA.log'
Invoke-Paso cass1 "$cf /tmp/s/05.cql" '05_Usuarios.log'
Invoke-Paso cass1 "$cf /tmp/s/06.cql" '06_Data.log'
Invoke-Paso cass1 "$cf /tmp/s/07.cql" '07_Consultas_negocio.log'
Invoke-Paso cass1 "$cf /tmp/s/f1.cql; nodetool ring eventope_ks | head -20; nodetool getendpoints eventope_ks lecturas_qr_por_evento 1:2026-12-15" 'F1_Fragmentacion_por_token.log'
Invoke-Paso cass1 'bash /tmp/s/08.sh' '08_Pruebas_Usuarios_Indices_Tracing.log'
Invoke-Paso cass1 'bash /tmp/s/09.sh' '09_Backups_Restore.log'
Copy-Respaldos cass1 /backups/cassandra cassandra

Write-Titulo 'Replicacion multi-datacenter (detiene y reinicia cass2)'
$log = Join-Path $script:DirEvid 'R1_Verificar_Replicacion.log'
& (Join-Path $dir 'Replicacion\Scripts\1. Verificar_Replicacion.ps1') *>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log

Write-Titulo 'RESUMEN de indices (ANTES / DESPUES / MEJORA) -> copiar al informe'
Select-String -Path (Join-Path $script:DirEvid '08_Pruebas_Usuarios_Indices_Tracing.log') -Pattern '^RESULTADO' | ForEach-Object { Write-Host "    $($_.Line)" }
Write-Host "`nListo. Evidencias en: $script:DirEvid" -ForegroundColor Green
